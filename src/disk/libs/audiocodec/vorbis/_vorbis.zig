// SPDX-License-Identifier: MIT
//! Ogg Vorbis as a stream: the three headers - what the sound is, its
//! comments, the setup its packets are decoded with - then audio packets,
//! decoded one at a time (`packet.zig`) and handed out across calls.
//!
//! **The length is exact.** Ogg pages carry granule positions - how many
//! samples the stream has given by the end of a page's last packet - and
//! the decoder holds to them: samples an encoder put before the sound are
//! left out where the first page says fewer than its packets give, and
//! the last page cuts the end where it says the sound stops. A stream
//! whose positions begin past 0 - cut from a longer one - counts from its
//! first sample. A file's length is its last page's position, found at
//! its end when it is opened.
//!
//! **A seek is exact.** A search halving the file finds the last page at
//! or before the sample asked for whose last packet begins on it;
//! decoding starts with that packet, which hands nothing out but makes
//! the next one whole, and the page's position says where the sound
//! goes on from. What lies between it and the sample is passed over.
//!
//! **A chain** - links one after another, each with headers of its own -
//! is played link by link. The call that hands out a link's last frames
//! stops there (ogg.zig finds where it ends), and the next reads the
//! following link's headers: its setup in memory of its own, the one
//! before given back; its comments the tags; the info its own, another
//! rate or channel count with it. The link count rises (`ACA_Link`). On a
//! file a link is what is measured and sought in: one whose last page is
//! not the file's ends where a halving search finds the next link's first,
//! and a seek moves within it. A link that cannot be decoded ends the
//! stream with why.
//!
//! **A container's track** (`_media.zig`) brings the three headers as its
//! setup, laced as Xiph laces them, and a packet at a time; its ticks say
//! where the packet's sound lies, not granule positions, and a seek moves
//! the track a long block before the frame asked for.
//!
//! The samples are handed out at 16 bits, rounded and held at their ends.
//! A stream of one or two channels is decoded; more are refused, as is
//! a floor of type 0.

const sdk = @import("sdk");
const exec = sdk.exec;
const ac = sdk.audiocodec;
const media = sdk.media;
const _stream = @import("../stream/_stream.zig");
const Stream = _stream.Stream;
const _media = @import("../stream/_media.zig");
const ogg = @import("../ogg/_ogg.zig");
const link = @import("../ogg/link.zig");
const setup = @import("setup.zig");
const imdct = @import("imdct.zig");
const packet = @import("packet.zig");
const comments = @import("comments.zig");

pub const Vorbis = struct {
    ogg: ogg.Ogg,
    /// The memory of the setup, the tables and the buffers.
    pool: ?*anyopaque,
    setup: setup.Setup,
    channels: u32,
    blocksizes: [2]u32,
    transforms: [2]imdct.Transform,
    /// For each channel: the block being decoded, the end of the block
    /// before kept to overlap, and the sound handed out.
    buffers: [2][*]f32,
    overlaps: [2][*]f32,
    outputs: [2][*]f32,
    /// The residue's classifications, `class_stride` for each vector.
    classifications: [*]u8,
    class_stride: u32,
    /// Each channel's floor: its points' amplitudes, which are drawn
    /// through, and whether it is used at all.
    final_y: [2][65]i32,
    step2: [2][65]bool,
    used: [2]bool,
    /// The block before - 0 for none - and where its falling slope starts,
    /// from its middle.
    previous_n: u32,
    previous_start: u32,
    /// The sound decoded: frames in the outputs, how many handed out.
    ready: u32,
    ready_start: u32,
    /// The granule position at the end of the sound decoded, -1 while not
    /// known; frames decoded while it was not.
    position: i64,
    produced: u64,
    /// After a seek: the granule position the sound goes on from; or,
    /// after one decoded from the start, the frames still to pass over.
    seeking: bool,
    target: u64,
    skip_frames: u64,
    /// The granule position of the first frame.
    start_offset: u64,
    /// Where the link's sound lies: its first audio packet's page and
    /// segment, and where in a file it ends - the next link's first page,
    /// or the file's end.
    extent: link.Link,
    /// What the link's first header says: its rate, and the bit rate it
    /// was coded for - 0 or less when it does not say.
    rate: u32,
    nominal: i32,
    /// The ACERR_* a link broke the stream with, 0 while it has not.
    broken: i32,
};

/// The headers read: the info filled in, the stream at the first audio
/// packet.
pub fn open(stream: *Stream) i32 {
    if (!ogg.canCheck(stream)) return ac.ACERR_UNSUPPORTED;
    const v = fresh(stream) orelse return ac.ACERR_NOMEMORY;
    ogg.begin(&v.ogg, null);
    const result = headers(stream, v);
    if (result != ac.ACERR_OK) return result;
    return settle(stream, v);
}

fn fresh(stream: *Stream) ?*Vorbis {
    const v = _stream.stateOf(stream, Vorbis) orelse return null;
    v.* = .{
        .ogg = undefined,
        .pool = null,
        .setup = undefined,
        .channels = 0,
        .blocksizes = .{ 0, 0 },
        .transforms = undefined,
        .buffers = undefined,
        .overlaps = undefined,
        .outputs = undefined,
        .classifications = undefined,
        .class_stride = 0,
        .final_y = undefined,
        .step2 = undefined,
        .used = .{ false, false },
        .previous_n = 0,
        .previous_start = 0,
        .ready = 0,
        .ready_start = 0,
        .position = -1,
        .produced = 0,
        .seeking = false,
        .target = 0,
        .skip_frames = 0,
        .start_offset = 0,
        .extent = .{ .audio_page = 0, .audio_segment = 0, .end = 0 },
        .rate = 0,
        .nominal = 0,
        .broken = 0,
    };
    return v;
}

/// A track of a container: its setup's three headers - what the sound
/// is, its comments, which the container's tags stand for, and the setup
/// - the info filled in.
pub fn openTrack(stream: *Stream, track: *const media.MediaTrack) i32 {
    const v = fresh(stream) orelse return ac.ACERR_NOMEMORY;
    const laced = (track.config orelse return ac.ACERR_CORRUPT)[0..track.config_size];
    // A byte of 2, the first two lengths in bytes of 255 and one less.
    if (laced.len < 1 or laced[0] != 2) return ac.ACERR_CORRUPT;
    var at: usize = 1;
    var lengths: [2]usize = .{ 0, 0 };
    for (&lengths) |*length| {
        while (true) {
            if (at >= laced.len) return ac.ACERR_CORRUPT;
            const byte = laced[at];
            at += 1;
            length.* += byte;
            if (byte != 255) break;
        }
    }
    if (lengths[0] + lengths[1] > laced.len - at) return ac.ACERR_CORRUPT;
    const first = laced[at..][0..lengths[0]];
    const last = laced[at + lengths[0] + lengths[1] ..];
    var result = identification(v, first);
    if (result != ac.ACERR_OK) return result;
    if (last.len < 7 or last[0] != 5 or !_stream.same(last[1..], "vorbis")) return ac.ACERR_CORRUPT;
    var bits: ogg.Bits = .{ .packet = last[7..] };
    result = setupFrom(stream, v, &bits);
    if (result != ac.ACERR_OK) return result;
    restart(v);
    stream.info.codec = ac.ACODEC_VORBIS;
    stream.info.rate = v.rate;
    stream.info.channels = v.channels;
    stream.info.bits = 16;
    stream.info.bitrate = if (v.nominal > 0) @intCast(v.nominal) else 0;
    return ac.ACERR_OK;
}

/// What the first header says: the channels, the block sizes, the rate
/// and the bit rate the sound was coded for.
fn identification(v: *Vorbis, head: []const u8) i32 {
    if (head.len < 30 or head[0] != 1 or !_stream.same(head[1..], "vorbis")) return ac.ACERR_CORRUPT;
    const channels: u32 = head[11];
    const rate = _stream.le32(head[12..16]);
    const short_bits = head[28] & 0x0F;
    const long_bits = head[28] >> 4;
    if (_stream.le32(head[7..11]) != 0 or channels == 0 or rate == 0 or head[29] & 1 == 0) return ac.ACERR_CORRUPT;
    if (short_bits < 6 or long_bits > 13 or short_bits > long_bits) return ac.ACERR_CORRUPT;
    if (channels > 2) return ac.ACERR_UNSUPPORTED;
    v.channels = channels;
    v.blocksizes = .{ @as(u32, 1) << @intCast(short_bits), @as(u32, 1) << @intCast(long_bits) };
    v.rate = rate;
    v.nominal = @bitCast(_stream.le32(head[20..24]));
    return ac.ACERR_OK;
}

/// A link's three headers read, the reader at its first page: what the
/// sound is, its comments into the tags, and its setup - in memory of its
/// own, the link before's given back - with the tables and buffers it
/// needs; then where its sound begins.
fn headers(stream: *Stream, v: *Vorbis) i32 {
    // What the sound is.
    if (!ogg.startPacket(stream, &v.ogg)) return failure(stream);
    var head: [30]u8 = undefined;
    const got = ogg.readBytes(stream, &v.ogg, &head);
    ogg.endPacket(stream, &v.ogg);
    var result = identification(v, head[0..got]);
    if (result != ac.ACERR_OK) return result;

    // Its comments.
    if (!ogg.startPacket(stream, &v.ogg)) return failure(stream);
    var kind: [7]u8 = undefined;
    if (ogg.readBytes(stream, &v.ogg, &kind) != kind.len or kind[0] != 3 or !_stream.same(kind[1..], "vorbis")) return ac.ACERR_CORRUPT;
    var reader: ogg.PacketReader = .{ .stream = stream, .ogg = &v.ogg };
    comments.read(&reader, stream);
    ogg.endPacket(stream, &v.ogg);

    // The setup.
    if (!ogg.startPacket(stream, &v.ogg)) return failure(stream);
    if (ogg.readBytes(stream, &v.ogg, &kind) != kind.len or kind[0] != 5 or !_stream.same(kind[1..], "vorbis")) return ac.ACERR_CORRUPT;
    var bits: ogg.Bits = .{ .stream = stream, .ogg = &v.ogg };
    result = setupFrom(stream, v, &bits);
    ogg.endPacket(stream, &v.ogg);
    if (result != ac.ACERR_OK) return result;

    // Where the sound begins, and where its positions start.
    v.start_offset = 0;
    if (v.ogg.segment < v.ogg.segments) {
        v.extent.audio_page = v.ogg.page_offset;
        v.extent.audio_segment = v.ogg.segment;
    } else {
        v.extent.audio_page = _stream.tell(stream);
        v.extent.audio_segment = 0;
        v.start_offset = startOffset(stream, v);
    }
    v.ogg.chained = true;
    return ac.ACERR_OK;
}

/// The setup read from `bits`, after its seven bytes of kind, into memory
/// of its own - the link before's given back - and the tables and buffers
/// it needs.
fn setupFrom(stream: *Stream, v: *Vorbis, bits: *ogg.Bits) i32 {
    const sys = stream.base.sys_base;
    const channels = v.channels;
    if (v.pool) |before| sys.DeletePool(before);
    v.pool = null;
    const pool = sys.CreatePool(exec.MEMF_ANY | exec.MEMF_CLEAR, 32 * 1024, 8 * 1024) orelse return ac.ACERR_NOMEMORY;
    v.pool = pool;
    const result = setup.read(bits, sys, stream.base.utility_base, pool, channels, &v.setup);
    if (result != ac.ACERR_OK) return result;

    // The tables and the buffers.
    const long = v.blocksizes[1];
    for (0..2) |size| {
        if (!imdct.init(sys, pool, v.blocksizes[size], &v.transforms[size])) return ac.ACERR_NOMEMORY;
    }
    for (0..channels) |channel| {
        v.buffers[channel] = setup.allocate(sys, pool, f32, long) orelse return ac.ACERR_NOMEMORY;
        v.overlaps[channel] = setup.allocate(sys, pool, f32, long / 2) orelse return ac.ACERR_NOMEMORY;
        v.outputs[channel] = setup.allocate(sys, pool, f32, long) orelse return ac.ACERR_NOMEMORY;
    }
    var stride: u32 = 1;
    for (v.setup.residues[0..v.setup.residue_count]) |*residue| {
        const actual = (long / 2) * (if (residue.kind == 2) channels else 1);
        const begin = @min(residue.begin, actual);
        const end = @min(residue.end, actual);
        if (end > begin) stride = @max(stride, (end - begin) / residue.partition_size);
    }
    v.class_stride = stride;
    v.classifications = setup.allocate(sys, pool, u8, stride * channels) orelse return ac.ACERR_NOMEMORY;
    return ac.ACERR_OK;
}

/// The link's length and the info: a file's link measured - where it
/// ends, its last page's position - and the reader set at its first sound
/// again; for a stream read once, the decoder made fresh.
fn settle(stream: *Stream, v: *Vorbis) i32 {
    var frames: u64 = 0;
    v.extent.end = stream.end;
    if (_stream.seekable(stream) and stream.has_end) {
        const last = link.measure(stream, &v.ogg, &v.extent);
        if (last > 0 and @as(u64, @intCast(last)) > v.start_offset) frames = @as(u64, @intCast(last)) - v.start_offset;
        if (!positionAt(stream, v, v.extent.audio_page, v.extent.audio_segment)) return ac.ACERR_READ;
    } else {
        restart(v);
    }

    const rate = v.rate;
    stream.info.codec = ac.ACODEC_VORBIS;
    stream.info.rate = rate;
    stream.info.channels = v.channels;
    stream.info.bits = 16;
    stream.info.frames = @intCast(@min(frames, 0xFFFF_FFFF));
    stream.info.bitrate = 0;
    if (v.nominal > 0) {
        stream.info.bitrate = @intCast(v.nominal);
    } else if (frames != 0 and v.extent.end > v.extent.audio_page) {
        stream.info.bitrate = @intCast(@min((v.extent.end - v.extent.audio_page) * 8 * rate / frames, 0xFFFF_FFFF));
    }
    comments.finishChapters(stream, @intCast(@min(frames * 1000 / rate, 0xFFFF_FFFF)));
    return ac.ACERR_OK;
}

/// What a link's end came to: the next begun, none following, or one that
/// cannot be decoded - why.
const Link = union(enum) { begun, none, failed: i32 };

/// The next link of a chain begun, when one follows: its headers read,
/// its comments the tags, the info its own, and the count of links one
/// more.
fn nextLink(stream: *Stream, v: *Vorbis) Link {
    if (!link.nextStart(stream, &v.ogg, "\x01vorbis")) return .none;
    _stream.clearTags(stream);
    var result = headers(stream, v);
    if (result == ac.ACERR_OK) result = settle(stream, v);
    if (result != ac.ACERR_OK) {
        v.broken = result;
        return .{ .failed = result };
    }
    _stream.nameInfo(stream);
    stream.links += 1;
    return .begun;
}

fn failure(stream: *Stream) i32 {
    return if (stream.failed) ac.ACERR_READ else ac.ACERR_CORRUPT;
}

/// The memory a stream's Vorbis holds given back.
pub fn free(stream: *Stream, v: *Vorbis) void {
    if (v.pool) |pool| stream.base.sys_base.DeletePool(pool);
    v.pool = null;
}

/// The granule position of the first frame: the first page with a
/// position, less what the packets that end on it and the pages before
/// give - 0 when that is less, or the pages are not all in the read-ahead
/// to be looked at.
fn startOffset(stream: *Stream, v: *const Vorbis) u64 {
    _stream.fill(stream);
    const bytes = _stream.available(stream);
    var at: usize = 0;
    var last_block: u32 = 0;
    var given: u64 = 0;
    var first_byte: ?u8 = null;
    var inside = false;
    while (at < bytes.len) {
        const head = ogg.pageAt(stream, bytes[at..]) orelse return 0;
        if (at + head.bytes > bytes.len) return 0;
        if (head.serial == v.ogg.serial) {
            var offset = at + head.head_bytes;
            for (bytes[at + 27 .. at + head.head_bytes]) |value| {
                if (!inside) {
                    inside = true;
                    first_byte = if (value > 0) bytes[offset] else null;
                }
                offset += value;
                if (value == 255) continue;
                inside = false;
                const block = blockOf(v, first_byte orelse continue);
                if (block == 0) continue;
                if (last_block != 0) given += (last_block + block) / 4;
                last_block = block;
            }
            if (head.granule >= 0) {
                const granule: u64 = @intCast(head.granule);
                return if (granule > given) granule - given else 0;
            }
        }
        at += head.bytes;
    }
    return 0;
}

/// The block size of the audio packet whose first byte is `byte`, 0 for
/// one that is no audio.
fn blockOf(v: *const Vorbis, byte: u8) u32 {
    if (byte & 1 != 0) return 0;
    const mask = (@as(u32, 1) << @intCast(v.setup.mode_bits)) - 1;
    const mode = (@as(u32, byte) >> 1) & mask;
    if (mode >= v.setup.mode_count) return 0;
    return v.blocksizes[@intFromBool(v.setup.modes[mode].long)];
}

/// The reader set at segment `segment` of the page at `offset`, and the
/// decoder made fresh: no block before, no position known.
fn positionAt(stream: *Stream, v: *Vorbis, offset: u64, segment: u32) bool {
    if (!link.readFrom(stream, &v.ogg, offset, segment)) return false;
    restart(v);
    return true;
}

/// The decoder made fresh: no block before, no position known, nothing
/// to hand out.
fn restart(v: *Vorbis) void {
    v.previous_n = 0;
    v.ready = 0;
    v.ready_start = 0;
    v.position = -1;
    v.produced = 0;
    v.seeking = false;
    v.skip_frames = 0;
}

// --- handing out ------------------------------------------------------------------

/// Up to `frames` frames into `out`: how many, 0 at the end. A call ends
/// with a link's last frame; the next goes on with the link after it.
pub fn decode(stream: *Stream, v: *Vorbis, out: [*]i16, frames: u32) i32 {
    if (v.broken != 0) return 0;
    var done: u32 = 0;
    while (done < frames) {
        if (v.ready_start >= v.ready and stream.media.base != null) {
            if (!nextPacket(stream, v)) break;
            continue;
        }
        if (v.ready_start >= v.ready) {
            switch (packet.decode(stream, v)) {
                .end => {
                    if (done != 0) break;
                    switch (nextLink(stream, v)) {
                        .begun => continue,
                        .none => break,
                        .failed => |code| return code,
                    }
                },
                .passed => {},
                .decoded => account(v),
            }
            continue;
        }
        const channels: usize = v.channels;
        const count = @min(v.ready - v.ready_start, frames - done);
        const into = out + @as(usize, done) * channels;
        for (0..channels) |channel| {
            const from = v.outputs[channel] + v.ready_start;
            for (0..count) |i| into[i * channels + channel] = toSixteen(from[i]);
        }
        v.ready_start += count;
        done += count;
    }
    if (done == 0 and stream.failed) return ac.ACERR_READ;
    return @intCast(done);
}

/// A container's next packet decoded: false at the end. The first packet
/// hands nothing out but places the sound; after a seek the first that
/// hands out does, for the one landed on begins its overlap only.
fn nextPacket(stream: *Stream, v: *Vorbis) bool {
    var packet_info: media.MediaPacket = .{};
    const bytes = _media.next(stream, &packet_info) orelse return false;
    if (packet.decodePacket(bytes, v) != .decoded) return true;
    if (v.ready == 0) {
        if (!v.seeking) _ = _media.place(&stream.media, packet_info.ticks);
        return true;
    }
    v.seeking = false;
    const start = _media.place(&stream.media, packet_info.ticks);
    _media.advance(&stream.media, v.ready);
    const span = _media.window(&stream.media, start, v.ready, 0) orelse {
        v.ready_start = v.ready;
        return true;
    };
    v.ready_start = span.first;
    v.ready = span.last;
    return true;
}

/// A sample at 16 bits: rounded to the nearest, held at the ends.
fn toSixteen(sample: f32) i16 {
    const scaled = @max(-32768.0, @min(sample * 32768.0, 32767.0));
    // Added to 1.5 * 2^23, the sum's low bits are the rounded value.
    const sum: f32 = scaled + 12582912.0;
    const word: u32 = @bitCast(sum);
    return @truncate(@as(i32, @bitCast(word)) - 0x4B40_0000);
}

/// A packet's sound held to the granule positions: the start of the
/// stream cut where the first page says, its end where the last does;
/// after a seek, what lies before the target passed over.
fn account(v: *Vorbis) void {
    const length: u64 = v.ready;
    const granule = v.ogg.packet_granule;
    const ends = v.ogg.packet_ends_stream;
    if (v.position < 0) {
        v.produced += length;
        if (granule >= 0) {
            const known: u64 = @intCast(granule);
            if (v.produced > known) {
                const extra: u32 = @intCast(@min(v.produced - known, length));
                if (ends) v.ready -= extra else v.ready_start += extra;
            }
            v.position = granule;
        }
    } else {
        v.position += @intCast(length);
        if (granule >= 0 and granule != v.position) {
            if (v.position > granule and ends) {
                const extra: u32 = @intCast(@min(@as(u64, @intCast(v.position - granule)), length));
                v.ready -= extra;
            }
            v.position = granule;
        }
    }
    if (v.skip_frames != 0) {
        const drop = @min(v.skip_frames, v.ready - v.ready_start);
        v.ready_start += @intCast(drop);
        v.skip_frames -= drop;
    }
    if (!v.seeking) return;
    if (v.position < 0) {
        v.ready_start = v.ready;
        return;
    }
    const end: u64 = @intCast(v.position);
    const left: u64 = v.ready - v.ready_start;
    if (end <= v.target) {
        v.ready_start = v.ready;
        if (end == v.target) v.seeking = false;
        return;
    }
    const first = end - left;
    if (first < v.target) v.ready_start += @intCast(v.target - first);
    v.seeking = false;
}

// --- seeking ----------------------------------------------------------------------

/// The stream moved to `frame` of the link being played, exactly.
pub fn seek(stream: *Stream, v: *Vorbis, frame: u32) i32 {
    if (stream.media.base != null) {
        // A long block early: the packet landed on only begins the
        // overlap.
        const result = _media.seek(stream, frame, v.blocksizes[1]);
        if (result != ac.ACERR_OK) return result;
        restart(v);
        v.seeking = true;
        return ac.ACERR_OK;
    }
    if (!_stream.seekable(stream)) return ac.ACERR_NOSEEK;
    if (v.broken != 0) return v.broken;
    const target = @as(u64, frame) + v.start_offset;
    if (frame != 0 and stream.has_end) {
        if (link.findPage(stream, &v.ogg, &v.extent, target)) |place| {
            if (!positionAt(stream, v, place.offset, place.segment)) return ac.ACERR_NOSEEK;
            v.seeking = true;
            v.target = target;
            return ac.ACERR_OK;
        }
    }
    // From the first packet, as when the stream was opened, the frames
    // before `frame` passed over.
    if (!positionAt(stream, v, v.extent.audio_page, v.extent.audio_segment)) return ac.ACERR_NOSEEK;
    v.skip_frames = frame;
    return ac.ACERR_OK;
}
