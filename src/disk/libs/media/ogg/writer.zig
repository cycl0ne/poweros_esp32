// SPDX-License-Identifier: MIT
//! An Ogg Opus file written (RFC 7845): one stream of Opus in Ogg's pages
//! (RFC 3533) - an `.opus` file - its sound held to the sample by the
//! pages' granule positions.
//!
//! **The head** is two pages of their own, written with the first packet
//! or at the end of a file of none: the OpusHead alone on the first - the
//! stream's beginning - made from the track's dOps, its numbers
//! little-endian; then the OpusTags: the vendor, "PowerOS media.library",
//! and the writer's tags as Vorbis comments - TITLE, ARTIST, ALBUM,
//! ALBUMARTIST, COMPOSER, GENRE, DESCRIPTION, DATE, TRACKNUMBER and
//! TRACKTOTAL.
//!
//! **The pages** of sound hold the packets as they come, each cut into
//! segments of 255 bytes and a last shorter one - a packet a multiple of
//! 255 long ends with an empty one - up to 255 segments a page. A page
//! ends before a packet that would not fit in it whole, and once it holds
//! a second of sound; a packet longer than a page's 255 segments goes on
//! over the next page, which says it continues one. Each page carries its
//! number in the stream, the stream's serial number and its CRC: the
//! polynomial 0x04C11DB7 over the whole page, the CRC's own field taken as
//! 0, by compression.library's Crc32Ogg - opened when the writer is taken
//! and closed when the file is finished. Without compression.library 1.3
//! the kind is not written: MERR_UNSUPPORTED.
//!
//! **The granule positions** count samples at 48 kHz from the stream's
//! first, the pre-skip among them: a page's is where the last packet that
//! ends on it ends - each packet's length read from its TOC - and -1 on a
//! page where none ends; the head's pages have 0. The last page ends the
//! stream, and its position leaves out what the last packet was filled up
//! with (its `padding_ns`), or what lies past the track's `length` where
//! that says less - never more than the last packet holds: the end a
//! decoder holds the sound to.
//!
//! **The serial number** is made from the time and where the writer lies
//! in memory, so two files put end to end - a chain - have streams of
//! their own.

const sdk = @import("sdk");
const dos = sdk.dos;
const media = sdk.media;
const compression = sdk.compression;
const CompressionBase = sdk.interface.compression.CompressionBase;
const _writer = @import("../writer/_writer.zig");
const Writer = _writer.Writer;
const Grown = _writer.Grown;

const none = ~@as(u32, 0);

/// A page ends once its packets hold a second of sound.
const page_samples_most = 48000;

/// The most segments a page has.
const page_segments = 255;

/// The vendor the OpusTags name.
const vendor = "PowerOS media.library";

/// The first revision of compression.library with Crc32Ogg.
const ogg_crc_revision = 3;

/// What the kind keeps of a file being written.
pub const State = struct {
    /// compression.library, whose Crc32Ogg sums each page.
    compression_base: *CompressionBase,
    /// The Opus track, `none` until it is added.
    track: u32,
    head_written: bool,
    /// The head's pages are being written: their positions are 0.
    heading: bool,
    serial: u32,
    /// The next page's number in the stream.
    sequence: u32,
    /// The page being filled: its segments' lengths, how many, and its
    /// bytes; whether it begins with the rest of a packet; where the last
    /// packet that ends on it ends (-1 for none); the samples of the
    /// packets that end on it.
    lacing: [page_segments]u8,
    segments: u32,
    body: Grown,
    continued: bool,
    page_granule: i64,
    page_samples: u64,
    /// The samples of every packet written, from the stream's first; the
    /// last packet's, and how many of them are its padding.
    granule: u64,
    last_samples: u64,
    padding: u64,
    /// The OpusHead's pre-skip, and the samples presented as the track's
    /// `length` says them at 48 kHz - 0 where it does not.
    pre_skip: u32,
    length: u64,
    /// Where the OpusTags are laid out before they are cut into segments.
    scratch: Grown,
};

fn stateOf(writer: *Writer) *State {
    return @ptrCast(@alignCast(writer.state.?));
}

/// The writer taken: an Ogg file is what this writes, and
/// compression.library, which sums its pages, is there to open.
pub fn startWriting(writer: *Writer) i32 {
    if (writer.kind != media.MEDIA_OGG) return media.MERR_UNSUPPORTED;
    const sys = writer.base.sys_base;
    const opened = sys.OpenLibrary(compression.COMPRESSIONNAME, 1) orelse return media.MERR_UNSUPPORTED;
    if (opened.version == 1 and opened.revision < ogg_crc_revision) {
        sys.CloseLibrary(opened);
        return media.MERR_UNSUPPORTED;
    }
    const state = _writer.stateOf(writer, State) orelse {
        sys.CloseLibrary(opened);
        return media.MERR_NOMEMORY;
    };
    state.* = .{
        .compression_base = @ptrCast(opened),
        .track = none,
        .head_written = false,
        .heading = false,
        .serial = serialOf(writer),
        .sequence = 0,
        .lacing = @splat(0),
        .segments = 0,
        .body = .{},
        .continued = false,
        .page_granule = -1,
        .page_samples = 0,
        .granule = 0,
        .last_samples = 0,
        .padding = 0,
        .pre_skip = 0,
        .length = 0,
        .scratch = .{},
    };
    return media.MERR_OK;
}

/// A serial number of the stream's own: the ticks since 1978 and where the
/// writer lies, mixed.
fn serialOf(writer: *Writer) u32 {
    var now: dos.DateStamp = .{};
    _ = writer.base.dos_base.DateStamp(&now);
    const minutes: u64 = @as(u64, @intCast(@max(now.days, 0))) * 1440 + @as(u64, @intCast(@max(now.minute, 0)));
    const ticks = minutes * 3000 + @as(u64, @intCast(@max(now.tick, 0)));
    const mixed = (ticks ^ @as(u64, @intFromPtr(writer))) *% 0x9E37_79B9_7F4A_7C15;
    return @truncate(mixed >> 32);
}

/// The one track taken: Opus with its dOps, of one or two channels or of
/// a mapping family that names its streams.
pub fn addTrack(writer: *Writer, track: u32) i32 {
    const state = stateOf(writer);
    const info = &writer.tracks[track].info;
    if (state.track != none) return media.MERR_UNSUPPORTED;
    if (info.kind != media.MTRACK_AUDIO or info.codec != media.MCODEC_OPUS) return media.MERR_UNSUPPORTED;
    const setup = setupOf(info) orelse return media.MERR_UNSUPPORTED;
    state.track = track;
    state.pre_skip = @as(u32, setup[2]) << 8 | setup[3];
    if (info.length != 0 and info.timescale != 0) {
        state.length = (info.length * 48000 + info.timescale / 2) / info.timescale;
    }
    return media.MERR_OK;
}

/// A track's dOps, when it is one: version 0, a channel at least, and -
/// for a mapping family other than 0 - the streams and the channels'
/// mapping after the 11 bytes every one has.
fn setupOf(info: *const media.MediaTrack) ?[]const u8 {
    const config = info.config orelse return null;
    const setup = config[0..info.config_size];
    if (setup.len < 11 or setup[0] != 0 or setup[1] == 0) return null;
    if (setup[10] == 0) {
        if (setup[1] > 2) return null;
        return setup[0..11];
    }
    const length = 13 + @as(usize, setup[1]);
    if (setup.len < length) return null;
    return setup[0..length];
}

/// A packet laid into the pages: the head first where it is not yet
/// written, the page ended before it where it would not fit whole or
/// already holds a second of sound.
pub fn writePacket(writer: *Writer, _: u32, packet: *const media.MediaPacket) i32 {
    const state = stateOf(writer);
    if (!state.head_written) {
        const result = writeHead(writer);
        if (result != media.MERR_OK) return result;
    }
    const bytes: []const u8 = if (packet.size != 0) packet.data.?[0..packet.size] else &.{};
    const samples = samplesOf(bytes) orelse (@as(u64, packet.duration) * 48000 + 500_000) / 1_000_000;
    const needed = bytes.len / 255 + 1;
    if (state.segments != 0 and (state.segments + needed > page_segments or state.page_samples >= page_samples_most)) {
        if (!endPage(writer, false)) return writer.failed;
    }
    if (!addPacket(writer, bytes)) return writer.failed;
    state.granule += samples;
    state.page_granule = @intCast(state.granule);
    state.page_samples += samples;
    state.last_samples = samples;
    state.padding = 0;
    if (packet.padding_ns > 0) {
        const padding: u64 = @intCast(packet.padding_ns);
        state.padding = @min((padding * 48000 + 500_000_000) / 1_000_000_000, samples);
    }
    return media.MERR_OK;
}

/// The samples a packet plays a channel at 48 kHz, by its TOC and its
/// frames' count; null for one that says none.
fn samplesOf(bytes: []const u8) ?u64 {
    if (bytes.len == 0) return null;
    const toc = bytes[0];
    const config = toc >> 3;
    // SILK's frames of 10, 20, 40 and 60 ms, the hybrid's of 10 and 20,
    // CELT's of 2.5, 5, 10 and 20.
    const silk = [4]u64{ 480, 960, 1920, 2880 };
    const celt = [4]u64{ 120, 240, 480, 960 };
    const frame: u64 = if (config < 12) silk[config & 3] else if (config < 16) (if (config & 1 == 0) 480 else 960) else celt[config & 3];
    const count: u64 = switch (toc & 3) {
        0 => 1,
        1, 2 => 2,
        else => if (bytes.len < 2) return null else bytes[1] & 0x3F,
    };
    if (count == 0) return null;
    return frame * count;
}

/// A packet's bytes laid into the page as segments; where the page fills
/// up in the middle of it, the page ended and the next begun with the
/// rest. False where memory or the writing failed.
fn addPacket(writer: *Writer, bytes: []const u8) bool {
    const state = stateOf(writer);
    var rest = bytes;
    while (true) {
        if (state.segments == page_segments) {
            if (!endPage(writer, false)) return false;
            state.continued = true;
        }
        const piece = @min(rest.len, 255);
        state.lacing[state.segments] = @intCast(piece);
        state.segments += 1;
        if (!state.body.add(writer.base.sys_base, rest[0..piece])) {
            _ = _writer.fail(writer, media.MERR_NOMEMORY);
            return false;
        }
        rest = rest[piece..];
        if (piece < 255) return true;
    }
}

/// The page written - its head, its segments' lengths, its CRC, its
/// bytes - the stream's beginning on the first and its end where `last`
/// says; and the next begun, empty.
fn endPage(writer: *Writer, last: bool) bool {
    const state = stateOf(writer);
    var head: [27 + page_segments]u8 = undefined;
    @memcpy(head[0..4], "OggS");
    head[4] = 0;
    var flags: u8 = 0;
    if (state.continued) flags |= 0x01;
    if (state.sequence == 0) flags |= 0x02;
    if (last) flags |= 0x04;
    head[5] = flags;
    putLe64(head[6..14], @bitCast(state.page_granule));
    putLe32(head[14..18], state.serial);
    putLe32(head[18..22], state.sequence);
    putLe32(head[22..26], 0);
    head[26] = @intCast(state.segments);
    @memcpy(head[27..][0..state.segments], state.lacing[0..state.segments]);
    const head_length = 27 + state.segments;
    const body = state.body.slice();
    const cb = state.compression_base;
    putLe32(head[22..26], cb.Crc32Ogg(cb.Crc32Ogg(0, &head, head_length), body.ptr, @intCast(body.len)));
    const written = _writer.put(writer, head[0..head_length]) and _writer.put(writer, body);
    state.sequence +%= 1;
    state.segments = 0;
    state.body.len = 0;
    state.continued = false;
    state.page_granule = if (state.heading) 0 else -1;
    state.page_samples = 0;
    return written;
}

/// The last page ended as the stream's end, its position trimmed, and
/// what the kind holds given back, compression.library closed. A file
/// without its track is left empty.
pub fn finishWriting(writer: *Writer) i32 {
    const state = stateOf(writer);
    const sys = writer.base.sys_base;
    var result: i32 = media.MERR_OK;
    if (state.track != none) {
        if (!state.head_written) result = writeHead(writer);
        if (result == media.MERR_OK) {
            state.page_granule = @intCast(endOf(state));
            if (!endPage(writer, true)) result = writer.failed;
        }
    }
    state.body.free(sys);
    state.scratch.free(sys);
    sys.CloseLibrary(state.compression_base.lib());
    if (result != media.MERR_OK) return result;
    return writer.failed;
}

/// Where the sound ends: every packet's samples less the last one's
/// padding, or the pre-skip and the track's length where that is less -
/// never before the last packet begins.
fn endOf(state: *const State) u64 {
    var end = state.granule - state.padding;
    if (state.length != 0) end = @min(end, state.pre_skip + state.length);
    return @max(end, state.granule - state.last_samples);
}

// --- the head -----------------------------------------------------------------------

/// The OpusHead on the first page, the OpusTags on the next.
fn writeHead(writer: *Writer) i32 {
    const state = stateOf(writer);
    const sys = writer.base.sys_base;
    state.head_written = true;
    state.heading = true;
    state.page_granule = 0;
    const setup = setupOf(&writer.tracks[state.track].info).?;

    // The dOps's numbers, big-endian, made little-endian; its streams and
    // mapping after them as they are.
    var opus_head: [19 + 2 + 255]u8 = undefined;
    @memcpy(opus_head[0..8], "OpusHead");
    opus_head[8] = 1;
    opus_head[9] = setup[1];
    opus_head[10] = setup[3];
    opus_head[11] = setup[2];
    opus_head[12] = setup[7];
    opus_head[13] = setup[6];
    opus_head[14] = setup[5];
    opus_head[15] = setup[4];
    opus_head[16] = setup[9];
    opus_head[17] = setup[8];
    opus_head[18] = setup[10];
    const mapping = setup[11..];
    @memcpy(opus_head[19..][0..mapping.len], mapping);
    if (!addPacket(writer, opus_head[0 .. 19 + mapping.len]) or !endPage(writer, false)) return writer.failed;

    const tags = &state.scratch;
    tags.len = 0;
    var count: u32 = 0;
    var ok = tags.add(sys, "OpusTags") and addLength(tags, sys, vendor.len) and tags.add(sys, vendor);
    const count_at = tags.len;
    ok = ok and addLength(tags, sys, 0);
    const kept = &writer.tags;
    const texts = [_]struct { name: []const u8, text: []const u8 }{
        .{ .name = "TITLE", .text = nameOf(&kept.title) },
        .{ .name = "ARTIST", .text = nameOf(&kept.artist) },
        .{ .name = "ALBUM", .text = nameOf(&kept.album) },
        .{ .name = "ALBUMARTIST", .text = nameOf(&kept.album_artist) },
        .{ .name = "COMPOSER", .text = nameOf(&kept.composer) },
        .{ .name = "GENRE", .text = nameOf(&kept.genre) },
        .{ .name = "DESCRIPTION", .text = nameOf(&kept.comment) },
    };
    for (texts) |field| {
        if (field.text.len == 0) continue;
        ok = ok and comment(tags, sys, field.name, field.text);
        count += 1;
    }
    const numbers = [_]struct { name: []const u8, value: u32 }{
        .{ .name = "DATE", .value = kept.year },
        .{ .name = "TRACKNUMBER", .value = kept.track },
        .{ .name = "TRACKTOTAL", .value = kept.tracks },
    };
    for (numbers) |field| {
        if (field.value == 0) continue;
        var digits: [10]u8 = undefined;
        ok = ok and comment(tags, sys, field.name, numberText(&digits, field.value));
        count += 1;
    }
    if (!ok) return _writer.fail(writer, media.MERR_NOMEMORY);
    putLe32(tags.bytes.?[count_at..][0..4], count);
    if (!addPacket(writer, tags.slice()) or !endPage(writer, false)) return writer.failed;
    state.heading = false;
    state.page_granule = -1;
    return media.MERR_OK;
}

/// A comment, `NAME=text`, after its length.
fn comment(tags: *Grown, sys: *sdk.interface.exec.ExecBase, name: []const u8, text: []const u8) bool {
    return addLength(tags, sys, name.len + 1 + text.len) and tags.add(sys, name) and tags.add(sys, "=") and tags.add(sys, text);
}

/// A length, 32 bits little-endian.
fn addLength(tags: *Grown, sys: *sdk.interface.exec.ExecBase, length: usize) bool {
    var bytes: [4]u8 = undefined;
    putLe32(&bytes, @intCast(length));
    return tags.add(sys, &bytes);
}

/// A NUL-terminated name's bytes.
fn nameOf(name: []const u8) []const u8 {
    var length: usize = 0;
    while (length < name.len and name[length] != 0) length += 1;
    return name[0..length];
}

/// A number's decimal digits, in `into`.
fn numberText(into: *[10]u8, value: u32) []const u8 {
    var left = value;
    var at: usize = into.len;
    while (true) {
        at -= 1;
        into[at] = @intCast('0' + left % 10);
        left /= 10;
        if (left == 0) break;
    }
    return into[at..];
}

// --- numbers ------------------------------------------------------------------------

fn putLe32(into: []u8, value: u32) void {
    into[0] = @truncate(value);
    into[1] = @truncate(value >> 8);
    into[2] = @truncate(value >> 16);
    into[3] = @truncate(value >> 24);
}

fn putLe64(into: []u8, value: u64) void {
    putLe32(into[0..4], @truncate(value));
    putLe32(into[4..8], @truncate(value >> 32));
}
