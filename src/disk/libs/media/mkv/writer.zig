// SPDX-License-Identifier: MIT
//! A Matroska file written - WebM for a film of VP8, VP9 or AV1 with Opus
//! or Vorbis: EBML's header, then a segment of a seek head, the info, the
//! tracks and the tags, the clusters of the packets as they come, and the
//! cues at the end.
//!
//! **A WebM** asked for (`MEDIA_WEBM`) takes those codecs alone and
//! refuses a track of any other - an H.264 picture, AAC, subtitles - so a
//! file that says it is one is one; its DocType is "webm" whatever its
//! tracks. A Matroska file of those codecs alone gets it as well.
//!
//! **The head** is written with the first packet, when every track is
//! known. The seek head has a room of its own, written again at the end
//! to name the cues as well; the info leaves a place for the length (a
//! `Void` of a Duration's size). Each track entry has its number, a unique
//! number, its codec and the setup as the codec's Matroska form wants it -
//! the avcC, hvcC or av1C record, the AudioSpecificConfig, FLAC's blocks
//! behind "fLaC", Opus's dOps made its OpusHead again - its sound's
//! priming as its CodecDelay, how long its frames last where they all do,
//! and its picture's size and colours or its sound's rate and channels.
//! A picture cropped (`MediaTrack.crop_left` ...) - an AV1 film coded at
//! a size larger than its own - is written at the size coded
//! (PixelWidth, PixelHeight), what is not shown as its PixelCrop, which a
//! player takes as it decodes. Its display size is left out: by default
//! the part shown, its pixels square, where a reader that sets a display
//! size against the whole picture would find them not.
//!
//! **The clusters** begin at a key picture of the first track of
//! pictures - every two seconds in a file of sound alone - and whenever a
//! block's time would not fit in the 16 bits a block counts from its
//! cluster in. The times are milliseconds (TimestampScale 1000000), a
//! sound's priming counted in as its blocks have it. A packet whose
//! length the track's frames do not all have, or whose sound ends early
//! (`padding_ns`), is a BlockGroup that says so - how long it lasts as
//! what it presents, the padding left out as ffmpeg leaves it, and the
//! padding as its DiscardPadding; every other a SimpleBlock. Each key
//! picture - each cluster's first block, in a file of sound alone - is a
//! cue point.
//!
//! **Going back**: a cluster is written with its size not known and the
//! size put in when it ends; the segment's size, the length and the seek
//! head's room at the end - each where the file can go back, else left
//! as it was, which a reader of a recording takes. The length runs to
//! where the last block ends, its priming counted in as its time has it
//! and a sound's padding at the end (`padding_ns`) left out, which is not
//! presented - and, for sound, half a frame past it, which the
//! microseconds its times are counted in may fall short by less than.

const sdk = @import("sdk");
const exec = sdk.exec;
const media = sdk.media;
const ExecBase = sdk.interface.exec.ExecBase;
const _writer = @import("../writer/_writer.zig");
const ebml = @import("ebml.zig");
const Writer = _writer.Writer;
const Grown = _writer.Grown;
const List = _writer.List;

const none = ~@as(u32, 0);
const nowhere = ~@as(u64, 0);

/// The seek head's room at the segment's start.
const seek_room = 128;

/// A file of sound alone gets a cluster this often, in milliseconds.
const sound_cluster_ms = 2000;

/// A cluster ends before it holds more than this.
const cluster_most = 5 * 1024 * 1024;

/// A cue point: when, which track, where its cluster begins in the
/// segment, and where its block is in the cluster's body.
const Cue = struct {
    ms: u64,
    track: u64,
    cluster: u64,
    relative: u64,
};

/// What the kind keeps of a track: its number in the blocks and its
/// unique one; how long its frames last where they all do, in
/// nanoseconds; its priming in nanoseconds, which its blocks' times count;
/// the time of its last block, in milliseconds.
const Out = struct {
    number: u64 = 0,
    uid: u64 = 0,
    default_ns: u64 = 0,
    delay_ns: u64 = 0,
    last_ms: i64 = 0,
};

/// What the kind keeps of a file being written.
pub const State = struct {
    tracks: [_writer.max_tracks]Out,
    head_written: bool,
    /// The first track of pictures, `none` for none.
    pictures: u32,
    /// Where the segment's size is, where its body begins, where the seek
    /// head's room is, and where the info, the tracks and the tags lie in
    /// the segment.
    segment_size_at: u64,
    segment_at: u64,
    seek_at: u64,
    info_at: u64,
    tracks_at: u64,
    tags_at: u64,
    /// The place for the length.
    duration_at: u64,
    /// The cluster being written: where it begins, `nowhere` for none;
    /// where its body begins, its time in milliseconds, its blocks and
    /// their bytes.
    cluster_at: u64,
    cluster_body_at: u64,
    cluster_ms: i64,
    cluster_blocks: u32,
    cluster_bytes: u64,
    /// Where the last block's sound or picture ends, in nanoseconds: its
    /// priming counted in, its padding not.
    end_ns: i64,
    cues: List(Cue),
    scratch: Grown,
};

fn stateOf(writer: *Writer) *State {
    return @ptrCast(@alignCast(writer.state.?));
}

/// The writer taken: a Matroska file, or a WebM, is what this writes.
pub fn startWriting(writer: *Writer) i32 {
    if (writer.kind != media.MEDIA_MKV and writer.kind != media.MEDIA_WEBM) return media.MERR_UNSUPPORTED;
    const state = _writer.stateOf(writer, State) orelse return media.MERR_NOMEMORY;
    state.* = .{
        .tracks = @splat(.{}),
        .head_written = false,
        .pictures = none,
        .segment_size_at = 0,
        .segment_at = 0,
        .seek_at = 0,
        .info_at = 0,
        .tracks_at = 0,
        .tags_at = 0,
        .duration_at = 0,
        .cluster_at = nowhere,
        .cluster_body_at = 0,
        .cluster_ms = 0,
        .cluster_blocks = 0,
        .cluster_bytes = 0,
        .end_ns = 0,
        .cues = .{},
        .scratch = .{},
    };
    return media.MERR_OK;
}

/// The codec's name in Matroska, or null for one it does not carry here.
fn codecId(codec: u32) ?[]const u8 {
    return switch (codec) {
        media.MCODEC_H264 => "V_MPEG4/ISO/AVC",
        media.MCODEC_H265 => "V_MPEGH/ISO/HEVC",
        media.MCODEC_AV1 => "V_AV1",
        media.MCODEC_VP8 => "V_VP8",
        media.MCODEC_VP9 => "V_VP9",
        media.MCODEC_MJPEG => "V_MJPEG",
        media.MCODEC_MPEG4V => "V_MPEG4/ISO/ASP",
        media.MCODEC_AAC => "A_AAC",
        media.MCODEC_MP3 => "A_MPEG/L3",
        media.MCODEC_ALAC => "A_ALAC",
        media.MCODEC_AC3 => "A_AC3",
        media.MCODEC_EAC3 => "A_EAC3",
        media.MCODEC_OPUS => "A_OPUS",
        media.MCODEC_FLAC => "A_FLAC",
        media.MCODEC_VORBIS => "A_VORBIS",
        media.MCODEC_DTS => "A_DTS",
        media.MCODEC_SRT => "S_TEXT/UTF8",
        media.MCODEC_ASS => "S_TEXT/ASS",
        media.MCODEC_PGS => "S_HDMV/PGS",
        else => null,
    };
}

/// Whether a codec cannot be decoded without its CodecPrivate.
fn needsSetup(codec: u32) bool {
    return switch (codec) {
        media.MCODEC_H264, media.MCODEC_H265, media.MCODEC_AAC, media.MCODEC_OPUS, media.MCODEC_FLAC, media.MCODEC_VORBIS, media.MCODEC_ALAC => true,
        else => false,
    };
}

/// How many samples a frame of a sound codec has, where every frame has
/// as many - as the reader counts them; 0 where they differ.
fn frameSamples(info: *const media.MediaTrack) u64 {
    return switch (info.codec) {
        media.MCODEC_AAC => 1024,
        media.MCODEC_AC3, media.MCODEC_EAC3 => 1536,
        media.MCODEC_MP3 => if (info.rate >= 32000) 1152 else 576,
        else => 0,
    };
}

/// A track taken, when Matroska has a name for its codec - one of WebM's
/// in a WebM - and it has the setup its codec must have.
pub fn addTrack(writer: *Writer, track: u32) i32 {
    const state = stateOf(writer);
    const info = &writer.tracks[track].info;
    if (codecId(info.codec) == null) return media.MERR_UNSUPPORTED;
    if (writer.kind == media.MEDIA_WEBM and !webmCodec(info.codec)) return media.MERR_UNSUPPORTED;
    if (needsSetup(info.codec) and info.config == null) return media.MERR_UNSUPPORTED;
    if (info.codec == media.MCODEC_OPUS and info.config_size < 11) return media.MERR_UNSUPPORTED;
    const out = &state.tracks[track];
    writer.tracks[track].own = out;
    out.* = .{ .number = track + 1, .uid = uidOf(track) };
    switch (info.kind) {
        media.MTRACK_VIDEO => {
            if (info.frame_rate != 0) out.default_ns = 1_000_000_000_000 / @as(u64, info.frame_rate);
            if (state.pictures == none) state.pictures = track;
        },
        media.MTRACK_AUDIO => {
            const samples = frameSamples(info);
            if (samples != 0 and info.rate != 0) out.default_ns = samples * 1_000_000_000 / info.rate;
            if (info.timescale != 0) out.delay_ns = (@as(u64, info.delay) * 1_000_000_000 + info.timescale / 2) / info.timescale;
        },
        media.MTRACK_TEXT => {},
        else => return media.MERR_UNSUPPORTED,
    }
    return media.MERR_OK;
}

/// A track's unique number: any that differs from the others' and is not
/// 0.
fn uidOf(track: u32) u64 {
    return (@as(u64, track) + 1) *% 0x9E37_79B9_7F4A_7C15 | 1;
}

/// A packet written as a block, in its cluster - a new one begun first
/// where this packet begins it.
pub fn writePacket(writer: *Writer, track: u32, packet: *const media.MediaPacket) i32 {
    const state = stateOf(writer);
    const info = &writer.tracks[track].info;
    const out = &state.tracks[track];
    if (!state.head_written) {
        const result = writeHead(writer);
        if (result != media.MERR_OK) return result;
    }
    const delay: i64 = if (info.kind == media.MTRACK_AUDIO) @intCast(out.delay_ns) else 0;
    const time_ns = packet.pts *| 1000 +| delay;
    const ms = @divFloor(time_ns + 500_000, 1_000_000);
    const key = packet.flags & media.MPKT_KEY != 0 or info.kind != media.MTRACK_VIDEO;

    const since = ms - state.cluster_ms;
    const begins = state.cluster_at == nowhere or
        (state.pictures != none and track == state.pictures and key and state.cluster_blocks != 0) or
        (state.pictures == none and since >= sound_cluster_ms) or
        since > 0x7FFF or since < -0x8000 or
        state.cluster_bytes + packet.size > cluster_most;
    if (begins) {
        endCluster(writer);
        if (!beginCluster(writer, ms)) return writer.failed;
    }
    const block_at = writer.position;
    if ((track == state.pictures and key) or (state.pictures == none and state.cluster_blocks == 0)) {
        const cue = Cue{
            .ms = @intCast(@max(0, ms)),
            .track = out.number,
            .cluster = state.cluster_at - state.segment_at,
            .relative = block_at - state.cluster_body_at,
        };
        if (!state.cues.append(writer.base.sys_base, cue)) return media.MERR_NOMEMORY;
    }
    if (!writeBlock(writer, out, packet, @intCast(ms - state.cluster_ms), ms, key)) return writer.failed;
    state.cluster_blocks += 1;
    state.cluster_bytes += packet.size;
    out.last_ms = ms;
    // A sound's times are whole microseconds, up to two short of where its
    // frames lie: half a frame more, and the length a reader counts down
    // to whole frames comes out at the sound's last.
    var ends = time_ns +| presentedNs(packet);
    if (info.kind == media.MTRACK_AUDIO and info.rate != 0) ends +|= @as(i64, 500_000_000 / info.rate);
    state.end_ns = @max(state.end_ns, ends);
    return media.MERR_OK;
}

/// How long what a packet presents lasts, in nanoseconds: its duration,
/// less its padding at the end, which is not presented.
fn presentedNs(packet: *const media.MediaPacket) i64 {
    return @max(0, @as(i64, packet.duration) * 1000 - @max(0, packet.padding_ns));
}

/// A block: a SimpleBlock - its track, its time from the cluster's, its
/// flags and the frame - or, where it says how long it lasts or what of
/// its sound is not presented, a BlockGroup of a Block and that.
fn writeBlock(writer: *Writer, out: *const Out, packet: *const media.MediaPacket, relative: i16, ms: i64, key: bool) bool {
    const frame: []const u8 = if (packet.size != 0) packet.data.?[0..packet.size] else &.{};
    const duration_ms = @divFloor(presentedNs(packet) + 500_000, 1_000_000);
    const usual = packet.duration == 0 or
        (out.default_ns != 0 and duration_ms == @as(i64, @intCast((out.default_ns + 500_000) / 1_000_000)));
    var head: [64]u8 = undefined;
    var at: usize = 0;
    const header_length: u64 = 4;
    if (usual and packet.padding_ns == 0) {
        at = putId(&head, at, ebml.SimpleBlock);
        at = putSize(&head, at, header_length + frame.len);
        at = blockHead(&head, at, out.number, relative, if (key) 0x80 else 0);
        return _writer.put(writer, head[0..at]) and _writer.put(writer, frame);
    }
    // What the group says of its Block: how long, what it needs, what of
    // its sound is not presented.
    var said: [40]u8 = undefined;
    var told: usize = 0;
    if (packet.duration != 0) told = putUint(&said, told, ebml.BlockDuration, @intCast(@max(0, duration_ms)));
    if (!key) {
        const back = out.last_ms - ms;
        told = putInt(&said, told, ebml.ReferenceBlock, if (back != 0) back else -1);
    }
    if (packet.padding_ns != 0) told = putInt(&said, told, ebml.DiscardPadding, packet.padding_ns);
    const block_body = header_length + frame.len;
    const block_length = 1 + sizeLength(block_body) + block_body;
    at = putId(&head, at, ebml.BlockGroup);
    at = putSize(&head, at, block_length + told);
    at = putId(&head, at, ebml.Block);
    at = putSize(&head, at, block_body);
    at = blockHead(&head, at, out.number, relative, 0);
    return _writer.put(writer, head[0..at]) and _writer.put(writer, frame) and _writer.put(writer, said[0..told]);
}

/// A block's own head: its track's number, its time from the cluster's,
/// its flags.
fn blockHead(into: []u8, from: usize, number: u64, relative: i16, flags: u8) usize {
    var at = putSize(into, from, number);
    const bits: u16 = @bitCast(relative);
    into[at] = @truncate(bits >> 8);
    into[at + 1] = @truncate(bits);
    into[at + 2] = flags;
    at += 3;
    return at;
}

/// A cluster begun at `ms`: its ID, its size not known - put in when it
/// ends - and its time.
fn beginCluster(writer: *Writer, ms: i64) bool {
    const state = stateOf(writer);
    var head: [24]u8 = undefined;
    var at = putId(&head, 0, ebml.Cluster);
    head[at] = 0x01;
    @memset(head[at + 1 .. at + 8], 0xFF);
    at += 8;
    const body = at;
    at = putUint(&head, at, ebml.Timestamp, @intCast(@max(0, ms)));
    state.cluster_at = writer.position;
    state.cluster_body_at = writer.position + body;
    state.cluster_ms = @max(0, ms);
    state.cluster_blocks = 0;
    state.cluster_bytes = 0;
    return _writer.put(writer, head[0..at]);
}

/// The cluster being written ended: its size put in where it can be.
fn endCluster(writer: *Writer) void {
    const state = stateOf(writer);
    if (state.cluster_at == nowhere) return;
    var size: [8]u8 = undefined;
    _writer.putBe64(&size, @as(u64, 0x01) << 56 | (writer.position - state.cluster_body_at));
    _ = _writer.patch(writer, state.cluster_at + 4, &size);
    state.cluster_at = nowhere;
}

/// The last cluster ended, the cues written, and where the file can go
/// back the seek head naming them, the length and the segment's size put
/// in. What the kind holds is given back either way.
pub fn finishWriting(writer: *Writer) i32 {
    const state = stateOf(writer);
    const sys = writer.base.sys_base;
    var result: i32 = media.MERR_OK;
    if (!state.head_written) result = writeHead(writer);
    if (result == media.MERR_OK) {
        endCluster(writer);
        const cues_at = writer.position - state.segment_at;
        const cues = state.cues.items();
        if (cues.len != 0) {
            var e = Elements{ .out = &state.scratch, .sys = sys };
            state.scratch.len = 0;
            const list = e.begin(ebml.Cues);
            for (cues) |cue| {
                const point = e.begin(ebml.CuePoint);
                e.uint(ebml.CueTime, cue.ms);
                const where = e.begin(ebml.CueTrackPositions);
                e.uint(ebml.CueTrack, cue.track);
                e.uint(ebml.CueClusterPosition, cue.cluster);
                e.uint(ebml.CueRelativePosition, cue.relative);
                e.end(where);
                e.end(point);
            }
            e.end(list);
            if (!e.ok) result = media.MERR_NOMEMORY else if (!_writer.put(writer, state.scratch.slice())) result = writer.failed;
        }
        if (result == media.MERR_OK) {
            // What only the end knows, where the file can go back to it.
            var room: [seek_room]u8 = undefined;
            fillSeekHead(state, &room, if (cues.len != 0) cues_at else nowhere);
            _ = _writer.patch(writer, state.seek_at, &room);
            var length: [11]u8 = undefined;
            length[0] = 0x44;
            length[1] = 0x89;
            length[2] = 0x88;
            const ms: f64 = @as(f64, @floatFromInt(@max(0, state.end_ns))) / 1_000_000.0;
            _writer.putBe64(length[3..11], @bitCast(ms));
            _ = _writer.patch(writer, state.duration_at, &length);
            var size: [8]u8 = undefined;
            _writer.putBe64(&size, @as(u64, 0x01) << 56 | (writer.position - state.segment_at));
            _ = _writer.patch(writer, state.segment_size_at, &size);
        }
    }
    state.cues.free(sys);
    state.scratch.free(sys);
    if (result != media.MERR_OK) return result;
    return writer.failed;
}

// --- the head -----------------------------------------------------------------------

/// Whether a codec is one a WebM carries: pictures of VP8, VP9 or AV1,
/// sound of Opus or Vorbis.
fn webmCodec(codec: u32) bool {
    return switch (codec) {
        media.MCODEC_VP8, media.MCODEC_VP9, media.MCODEC_AV1, media.MCODEC_OPUS, media.MCODEC_VORBIS => true,
        else => false,
    };
}

/// Whether the file is a WebM: asked for as one, or of WebM's codecs and
/// nothing else.
fn webm(writer: *const Writer) bool {
    if (writer.kind == media.MEDIA_WEBM) return true;
    for (writer.tracks[0..writer.track_count]) |*track| {
        if (!webmCodec(track.info.codec)) return false;
    }
    return writer.track_count != 0;
}

/// EBML's header, the segment's head, the seek head's room, the info, the
/// tracks and the tags, written.
fn writeHead(writer: *Writer) i32 {
    const state = stateOf(writer);
    const sys = writer.base.sys_base;
    state.head_written = true;
    var e = Elements{ .out = &state.scratch, .sys = sys };
    state.scratch.len = 0;
    const header = e.begin(ebml.EBML);
    e.uint(0x4286, 1);
    e.uint(0x42F7, 1);
    e.uint(0x42F2, 4);
    e.uint(0x42F3, 8);
    e.string(ebml.DocType, if (webm(writer)) "webm" else "matroska");
    e.uint(0x4287, 4);
    e.uint(0x4285, 2);
    e.end(header);
    e.id(ebml.Segment);
    const size_at = state.scratch.len;
    e.bytes(&[_]u8{ 0x01, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF });
    const segment = state.scratch.len;
    const base = writer.position;
    state.segment_size_at = base + size_at;
    state.segment_at = base + segment;
    state.seek_at = state.segment_at;
    e.zeros(seek_room);

    state.info_at = state.scratch.len - segment;
    const info = e.begin(ebml.Info);
    e.uint(ebml.TimestampScale, 1_000_000);
    e.string(0x4D80, "PowerOS media.library");
    e.string(0x5741, "PowerOS media.library");
    const title = nameOf(&writer.tags.title);
    if (title.len != 0) e.string(ebml.Title, title);
    // The length's place: a Void as long as a Duration of 8 bytes.
    state.duration_at = base + state.scratch.len;
    e.id(ebml.Void);
    e.bytes(&[_]u8{0x89});
    e.zeros(9);
    e.end(info);

    state.tracks_at = state.scratch.len - segment;
    const tracks = e.begin(ebml.Tracks);
    for (0..writer.track_count) |number| trackEntry(writer, &e, @intCast(number));
    e.end(tracks);

    state.tags_at = nowhere;
    if (anyTags(writer)) {
        state.tags_at = state.scratch.len - segment;
        writeTags(writer, &e);
    }
    if (!e.ok) return media.MERR_NOMEMORY;
    fillSeekHead(state, state.scratch.bytes.?[segment..][0..seek_room], nowhere);
    if (!_writer.put(writer, state.scratch.slice())) return writer.failed;
    return media.MERR_OK;
}

/// The seek head's room filled: a SeekHead naming the info, the tracks,
/// the tags and the cues where there are any, and a Void after it.
fn fillSeekHead(state: *const State, room: *[seek_room]u8, cues_at: u64) void {
    var at: usize = 0;
    at = putId(room, at, ebml.SeekHead);
    const size_at = at;
    at += 1;
    const entries = [_]struct { id: u32, where: u64 }{
        .{ .id = ebml.Info, .where = state.info_at },
        .{ .id = ebml.Tracks, .where = state.tracks_at },
        .{ .id = ebml.Tags, .where = state.tags_at },
        .{ .id = ebml.Cues, .where = cues_at },
    };
    for (entries) |entry| {
        if (entry.where == nowhere) continue;
        at = putId(room, at, ebml.Seek);
        room[at] = 0x80 | 18;
        at += 1;
        at = putId(room, at, ebml.SeekID);
        room[at] = 0x84;
        _writer.putBe32(room[at + 1 ..][0..4], entry.id);
        at += 5;
        at = putId(room, at, ebml.SeekPosition);
        room[at] = 0x88;
        _writer.putBe64(room[at + 1 ..][0..8], entry.where);
        at += 9;
    }
    room[size_at] = @intCast(0x80 | (at - size_at - 1));
    // The rest a Void: its ID, a size of two bytes, nothing.
    const rest = seek_room - at;
    room[at] = ebml.Void;
    room[at + 1] = 0x40 | @as(u8, @intCast((rest - 3) >> 8));
    room[at + 2] = @truncate(rest - 3);
    @memset(room[at + 3 ..], 0);
}

/// A track's entry.
fn trackEntry(writer: *Writer, e: *Elements, number: u32) void {
    const state = stateOf(writer);
    const info = &writer.tracks[number].info;
    const out = &state.tracks[number];
    const entry = e.begin(ebml.TrackEntry);
    e.uint(ebml.TrackNumber, out.number);
    e.uint(ebml.TrackUID, out.uid);
    e.uint(ebml.TrackType, switch (info.kind) {
        media.MTRACK_VIDEO => 1,
        media.MTRACK_AUDIO => 2,
        else => 0x11,
    });
    e.uint(0x9C, 0);
    const language = nameOf(&info.language);
    e.string(ebml.Language, if (language.len != 0) language else "und");
    const name = nameOf(&info.name);
    if (name.len != 0) e.string(ebml.Name, name);
    e.string(ebml.CodecID, codecId(info.codec).?);
    if (info.config) |config| codecPrivate(e, info.codec, config[0..info.config_size]);
    if (out.delay_ns != 0) e.uint(ebml.CodecDelay, out.delay_ns);
    // Opus's decoder wants 80 ms before a place it starts at.
    if (info.codec == media.MCODEC_OPUS) e.uint(0x56BB, 80_000_000);
    if (out.default_ns != 0) e.uint(ebml.DefaultDuration, out.default_ns);
    switch (info.kind) {
        media.MTRACK_VIDEO => {
            const video = e.begin(ebml.Video);
            const across = info.crop_left + info.crop_right;
            const down = info.crop_top + info.crop_bottom;
            e.uint(ebml.PixelWidth, info.width + across);
            e.uint(ebml.PixelHeight, info.height + down);
            if (info.crop_bottom != 0) e.uint(ebml.PixelCropBottom, info.crop_bottom);
            if (info.crop_top != 0) e.uint(ebml.PixelCropTop, info.crop_top);
            if (info.crop_left != 0) e.uint(ebml.PixelCropLeft, info.crop_left);
            if (info.crop_right != 0) e.uint(ebml.PixelCropRight, info.crop_right);
            if (info.matrix != 2 or info.transfer != 2 or info.primaries != 2 or info.range != 0 or info.peak != 0) {
                const colour = e.begin(ebml.Colour);
                e.uint(ebml.MatrixCoefficients, info.matrix);
                if (info.range != 0) e.uint(ebml.Range, info.range);
                e.uint(ebml.TransferCharacteristics, info.transfer);
                e.uint(ebml.Primaries, info.primaries);
                if (info.peak != 0) e.uint(ebml.MaxCLL, info.peak);
                e.end(colour);
            }
            e.end(video);
        },
        media.MTRACK_AUDIO => {
            const audio = e.begin(ebml.Audio);
            e.float(ebml.SamplingFrequency, @floatFromInt(info.rate));
            e.uint(ebml.Channels, @max(info.channels, 1));
            if (info.bits != 0) e.uint(ebml.BitDepth, info.bits);
            e.end(audio);
        },
        else => {},
    }
    e.end(entry);
}

/// A track's setup as its codec's Matroska form wants it: FLAC's blocks
/// behind "fLaC", Opus's dOps made its OpusHead - little-endian, named -
/// every other as it is.
fn codecPrivate(e: *Elements, codec: u32, setup: []const u8) void {
    switch (codec) {
        media.MCODEC_FLAC => {
            e.id(ebml.CodecPrivate);
            e.size(4 + setup.len);
            e.bytes("fLaC");
            e.bytes(setup);
        },
        media.MCODEC_OPUS => {
            var head: [64]u8 = undefined;
            @memcpy(head[0..8], "OpusHead");
            head[8] = 1;
            head[9] = setup[1];
            head[10] = setup[3];
            head[11] = setup[2];
            head[12] = setup[7];
            head[13] = setup[6];
            head[14] = setup[5];
            head[15] = setup[4];
            head[16] = setup[9];
            head[17] = setup[8];
            head[18] = setup[10];
            const mapping = @min(setup.len - 11, head.len - 19);
            @memcpy(head[19..][0..mapping], setup[11..][0..mapping]);
            e.binary(ebml.CodecPrivate, head[0 .. 19 + mapping]);
        },
        else => e.binary(ebml.CodecPrivate, setup),
    }
}

/// Whether the writer was given any tag.
fn anyTags(writer: *const Writer) bool {
    const kept = &writer.tags;
    return kept.title[0] != 0 or kept.artist[0] != 0 or kept.album[0] != 0 or kept.album_artist[0] != 0 or
        kept.composer[0] != 0 or kept.genre[0] != 0 or kept.comment[0] != 0 or kept.year != 0 or kept.track != 0;
}

/// The tags: a tag of the whole file (level 50) - the album, its artist,
/// the composer, the genre, a comment, the year, the place on the album,
/// and the title of a film - and one of level 30 for a song's own title
/// and an artist other than the album's, as a reader takes them.
fn writeTags(writer: *Writer, e: *Elements) void {
    const kept = &writer.tags;
    var pictures = false;
    for (writer.tracks[0..writer.track_count]) |*track| {
        if (track.info.kind == media.MTRACK_VIDEO) pictures = true;
    }
    const title = nameOf(&kept.title);
    const artist = nameOf(&kept.artist);
    const album_artist = nameOf(&kept.album_artist);
    const whole_artist = if (album_artist.len != 0) album_artist else artist;
    const list = e.begin(ebml.Tags);
    const whole = e.begin(ebml.Tag);
    const targets = e.begin(ebml.Targets);
    e.uint(ebml.TargetTypeValue, 50);
    e.end(targets);
    if (pictures) simpleTag(e, "TITLE", title);
    simpleTag(e, "ALBUM", nameOf(&kept.album));
    simpleTag(e, "ARTIST", whole_artist);
    simpleTag(e, "COMPOSER", nameOf(&kept.composer));
    simpleTag(e, "GENRE", nameOf(&kept.genre));
    simpleTag(e, "COMMENT", nameOf(&kept.comment));
    if (kept.year != 0) {
        var digits: [10]u8 = undefined;
        simpleTag(e, "DATE_RELEASED", numberText(&digits, kept.year));
    }
    if (kept.track != 0) {
        var digits: [10]u8 = undefined;
        simpleTag(e, "PART_NUMBER", numberText(&digits, kept.track));
    }
    if (kept.tracks != 0) {
        var digits: [10]u8 = undefined;
        simpleTag(e, "TOTAL_PARTS", numberText(&digits, kept.tracks));
    }
    e.end(whole);
    const own_title = !pictures and title.len != 0;
    const own_artist = artist.len != 0 and !same(artist, whole_artist);
    if (own_title or own_artist) {
        const song = e.begin(ebml.Tag);
        const song_targets = e.begin(ebml.Targets);
        e.uint(ebml.TargetTypeValue, 30);
        e.end(song_targets);
        if (own_title) simpleTag(e, "TITLE", title);
        if (own_artist) simpleTag(e, "ARTIST", artist);
        e.end(song);
    }
    e.end(list);
}

fn simpleTag(e: *Elements, name: []const u8, text: []const u8) void {
    if (text.len == 0) return;
    const simple = e.begin(ebml.SimpleTag);
    e.string(ebml.TagName, name);
    e.string(ebml.TagString, text);
    e.end(simple);
}

fn same(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        if (x != y) return false;
    }
    return true;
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

/// A NUL-terminated name's bytes.
fn nameOf(name: []const u8) []const u8 {
    var length: usize = 0;
    while (length < name.len and name[length] != 0) length += 1;
    return name[0..length];
}

// --- EBML written -------------------------------------------------------------------

/// An ID's bytes, as many as it has. Not inlined: with the ID known where
/// it is called, the ESP32-S3's compiler folds the bytes into a constant
/// it then cannot load (LLVM's Xtensa backend: "Cannot select
/// PCREL_WRAPPER TargetConstantPool").
noinline fn putId(into: []u8, from: usize, id: u32) usize {
    var at = from;
    var shift: u5 = if (id > 0xFF_FFFF) 24 else if (id > 0xFFFF) 16 else if (id > 0xFF) 8 else 0;
    while (true) {
        into[at] = @truncate(id >> shift);
        at += 1;
        if (shift == 0) break;
        shift -= 8;
    }
    return at;
}

/// The bytes a size takes: the fewest whose all-ones value it is below.
fn sizeLength(value: u64) usize {
    var length: usize = 1;
    while (length < 8 and value >= (@as(u64, 1) << @intCast(7 * length)) - 1) length += 1;
    return length;
}

/// A size, in as few bytes as it takes.
fn putSize(into: []u8, from: usize, value: u64) usize {
    const length = sizeLength(value);
    const marked = value | @as(u64, 1) << @intCast(7 * length);
    var n: usize = 0;
    while (n < length) : (n += 1) into[from + n] = @truncate(marked >> @intCast(8 * (length - 1 - n)));
    return from + length;
}

/// An unsigned integer element, in as few bytes as it takes.
fn putUint(into: []u8, from: usize, id: u32, value: u64) usize {
    var length: usize = 1;
    while (length < 8 and value >> @intCast(8 * length) != 0) length += 1;
    var at = putId(into, from, id);
    at = putSize(into, at, length);
    var n: usize = 0;
    while (n < length) : (n += 1) into[at + n] = @truncate(value >> @intCast(8 * (length - 1 - n)));
    return at + length;
}

/// A signed integer element, in as few bytes as it takes.
fn putInt(into: []u8, from: usize, id: u32, value: i64) usize {
    var length: usize = 1;
    while (length < 8) : (length += 1) {
        const bits: u6 = @intCast(8 * length - 1);
        const low = -(@as(i64, 1) << bits);
        if (value >= low and value < -low) break;
    }
    const raw: u64 = @bitCast(value);
    var at = putId(into, from, id);
    at = putSize(into, at, length);
    var n: usize = 0;
    while (n < length) : (n += 1) into[at + n] = @truncate(raw >> @intCast(8 * (length - 1 - n)));
    return at + length;
}

/// Elements laid out in a growing block: a master begun with a size of
/// four bytes, which its end puts in. `ok` is false once the memory ran
/// out.
const Elements = struct {
    out: *Grown,
    sys: *ExecBase,
    ok: bool = true,

    fn bytes(e: *Elements, data: []const u8) void {
        if (e.ok and !e.out.add(e.sys, data)) e.ok = false;
    }

    fn zeros(e: *Elements, count: usize) void {
        const nothing: [32]u8 = @splat(0);
        var left = count;
        while (left > 0) {
            const piece = @min(left, nothing.len);
            e.bytes(nothing[0..piece]);
            left -= piece;
        }
    }

    fn id(e: *Elements, value: u32) void {
        var into: [4]u8 = undefined;
        e.bytes(into[0..putId(&into, 0, value)]);
    }

    fn size(e: *Elements, value: u64) void {
        var into: [8]u8 = undefined;
        e.bytes(into[0..putSize(&into, 0, value)]);
    }

    fn uint(e: *Elements, element: u32, value: u64) void {
        var into: [16]u8 = undefined;
        e.bytes(into[0..putUint(&into, 0, element, value)]);
    }

    fn float(e: *Elements, element: u32, value: f64) void {
        e.id(element);
        e.size(8);
        var into: [8]u8 = undefined;
        _writer.putBe64(&into, @bitCast(value));
        e.bytes(&into);
    }

    fn string(e: *Elements, element: u32, text: []const u8) void {
        e.binary(element, text);
    }

    fn binary(e: *Elements, element: u32, data: []const u8) void {
        e.id(element);
        e.size(data.len);
        e.bytes(data);
    }

    /// A master begun: where its size is.
    fn begin(e: *Elements, element: u32) usize {
        e.id(element);
        const at = e.out.len;
        e.bytes(&[_]u8{ 0x10, 0, 0, 0 });
        return at;
    }

    /// The master whose size is at `at` ended: its size put in.
    fn end(e: *Elements, at: usize) void {
        if (!e.ok) return;
        const length: u32 = @intCast(e.out.len - at - 4);
        _writer.putBe32(e.out.bytes.?[at..][0..4], 0x1000_0000 | length);
    }
};
