// SPDX-License-Identifier: MIT
//! An MP4 written in fragments (ISO/IEC 14496-12, its codecs' boxes
//! 14496-14 and -15): a head that describes the tracks and holds no
//! packet, then fragments one after the other, each its own index and its
//! packets, then the fragments' index for seeking.
//!
//! **The head** is `ftyp` and a `moov`: the movie's header, a `trak` for
//! each track - its header, its media's header and handler, the sample
//! entry its decoder is set up from (`avc1` with the avcC record, `hvc1`,
//! `av01`, `mp4a` with the AudioSpecificConfig in an `esds`, `Opus`,
//! `fLaC`, `alac`, `jpeg`), sample tables with nothing in them, and an
//! edit where the track begins later than its first packet - then `mvex`,
//! which says the packets are in fragments, and the tags (`udta`). It is
//! written with the first fragment, when every track's start is known.
//! A picture cropped (`MediaTrack.crop_left` ...) - an AV1 film coded at
//! a size larger than its own - has the size coded in its sample entry
//! and in its track's header, the part shown as its clean aperture
//! (`clap`), and its pixels said square (`pasp`): a reader that sets the
//! header's size against the entry's, or an AV1 frame's render size
//! against its frame size, for the shape of a pixel finds it square.
//!
//! **A fragment** is a `moof` - for each track that has packets in it a
//! `traf`: its decode time at the start (`tfdt`) and a run (`trun`) of
//! each packet's length, size, flags and how much later it is shown - and
//! an `mdat` of the packets, a track's after the other's. Packets are
//! held in memory until their fragment is written: a fragment ends before
//! a key picture of the first track of pictures, after two seconds of a
//! file of sound alone, or at 8 MiB. A file cut off has every fragment
//! before the cut: each is whole on its own.
//!
//! **The times** are each track's ticks. A time a reader made of ticks,
//! rounded down to the microsecond, is turned back into the very ticks
//! (`_writer.ticksUp`); the track's priming (`delay`) is added, and the
//! edit starts the track past it. A packet lasts until the next is
//! decoded - the last of a fragment until the packet that ended the
//! fragment, where one did, so a recording's picture before a still
//! stretch is shown until the next picture comes, and the track's
//! fragments follow each other without a gap -, the last of the file as
//! long as it says. A track whose packets come with decode
//! times that go back - a Matroska file's pictures, which keep only when
//! each is shown - is decoded at the times its pictures are shown, in
//! order, and shown that much later as it needs so no picture is shown
//! before it is decoded: the edit starts it that much later too.
//!
//! **At the end** the `mfra` lists for each track where its fragments
//! begin and the time of the first key packet of each, and where the file
//! can go back, the movie's length is put into its header - and a track's
//! into its edit where its last packet was filled up past the end
//! (`padding_ns`), an encoder's sound, so the track ends where the sound
//! does and not with the silence its last packet was made whole with.

const sdk = @import("sdk");
const exec = sdk.exec;
const media = sdk.media;
const ExecBase = sdk.interface.exec.ExecBase;
const _writer = @import("../writer/_writer.zig");
const Writer = _writer.Writer;
const Grown = _writer.Grown;
const List = _writer.List;
const putBe32 = _writer.putBe32;
const ticksUp = _writer.ticksUp;

/// A fragment is written before it holds more than this.
const fragment_most = 8 * 1024 * 1024;

/// A file of sound alone is cut into fragments this long.
const sound_fragment_us = 2_000_000;

const none = ~@as(u32, 0);

/// A packet held for its fragment: its size and flags, when it is shown
/// and decoded and how long it lasts in the track's ticks, the priming
/// counted in; and once its fragment is laid out, its length and how much
/// later it is shown in the run.
const Held = struct {
    size: u32,
    flags: u32,
    pts: i64,
    dts: i64,
    duration: i64,
    run_duration: u32 = 0,
    run_offset: i32 = 0,
};

/// A fragment's first key packet of a track, for the `mfra`: its time
/// shown, where its fragment begins, which `traf` of it, which packet of
/// the run.
const Entry = struct {
    time: u64,
    moof: u64,
    traf: u32,
    sample: u32,
};

/// Where a track's decode times come from: not known before its first
/// fragment, the packets' own, or the times its pictures are shown.
const Order = enum(u8) { unknown, decoded, shown };

/// What the kind keeps of a track.
const Out = struct {
    data: Grown = .{},
    held: List(Held) = .{},
    sorted: List(i64) = .{},
    entries: List(Entry) = .{},
    order: Order = .unknown,
    /// How much later than decoded its pictures are shown, for a track
    /// decoded at its shown times; where its edit starts it.
    shift: i64 = 0,
    edit: i64 = 0,
    /// Where its next fragment is decoded from, for a track decoded at
    /// its shown times; when its last packet written is decoded, and where
    /// its last fragment ended; whether anything of it was written.
    next_dts: i64 = 0,
    last_dts: i64 = 0,
    end: i64 = 0,
    written: bool = false,
    /// The ticks its last packet handed in was filled up with past the
    /// end (`padding_ns`), and where its edit's length lies in the file,
    /// to be put in at the end - 0 where its length is known or it has no
    /// edit.
    padding: i64 = 0,
    edit_length_at: u64 = 0,
    /// When the packet that ends its held packets' fragment is decoded,
    /// in its ticks - the next fragment's first -, or null where none
    /// came after them.
    following: ?i64 = null,
};

/// What the kind keeps of a file being written.
pub const State = struct {
    tracks: [_writer.max_tracks]Out,
    head_written: bool,
    sequence: u32,
    /// The packets held, their bytes, and the first one's time.
    held_count: u32,
    held_bytes: usize,
    first_us: i64,
    /// The first track of pictures, `none` for none.
    pictures: u32,
    movie_timescale: u32,
    /// Where the movie's length is in its header, to be put in at the end.
    length_at: u64,
    scratch: Grown,
};

fn stateOf(writer: *Writer) *State {
    return @ptrCast(@alignCast(writer.state.?));
}

/// The writer taken: an MP4 is what this writes.
pub fn startWriting(writer: *Writer) i32 {
    if (writer.kind != media.MEDIA_MP4) return media.MERR_UNSUPPORTED;
    const state = _writer.stateOf(writer, State) orelse return media.MERR_NOMEMORY;
    state.* = .{
        .tracks = @splat(.{}),
        .head_written = false,
        .sequence = 0,
        .held_count = 0,
        .held_bytes = 0,
        .first_us = 0,
        .pictures = none,
        .movie_timescale = 1000,
        .length_at = 0,
        .scratch = .{},
    };
    return media.MERR_OK;
}

/// The sample entry a codec is written with, `none` for a codec an MP4
/// does not carry here.
fn entryOf(codec: u32) u32 {
    return switch (codec) {
        media.MCODEC_H264 => kind("avc1"),
        media.MCODEC_H265 => kind("hvc1"),
        media.MCODEC_AV1 => kind("av01"),
        media.MCODEC_MJPEG => kind("jpeg"),
        media.MCODEC_AAC, media.MCODEC_MP3 => kind("mp4a"),
        media.MCODEC_OPUS => kind("Opus"),
        media.MCODEC_FLAC => kind("fLaC"),
        media.MCODEC_ALAC => kind("alac"),
        else => none,
    };
}

/// Whether a codec's sample entry cannot be written without its setup.
fn needsSetup(codec: u32) bool {
    return switch (codec) {
        media.MCODEC_H264, media.MCODEC_H265, media.MCODEC_AV1, media.MCODEC_AAC, media.MCODEC_OPUS, media.MCODEC_FLAC, media.MCODEC_ALAC => true,
        else => false,
    };
}

/// A track taken, when its codec has a sample entry here and the setup it
/// must have.
pub fn addTrack(writer: *Writer, track: u32) i32 {
    const state = stateOf(writer);
    const info = &writer.tracks[track].info;
    if (info.kind != media.MTRACK_VIDEO and info.kind != media.MTRACK_AUDIO) return media.MERR_UNSUPPORTED;
    if (entryOf(info.codec) == none) return media.MERR_UNSUPPORTED;
    if (needsSetup(info.codec) and info.config == null) return media.MERR_UNSUPPORTED;
    writer.tracks[track].own = &state.tracks[track];
    // Its edit starts it past its priming; a track decoded at its shown
    // times adds their wait at its first fragment.
    state.tracks[track].edit = info.delay;
    if (info.kind == media.MTRACK_VIDEO and state.pictures == none) state.pictures = track;
    return media.MERR_OK;
}

/// A packet held for its fragment - the fragment written first when the
/// packet begins the next.
pub fn writePacket(writer: *Writer, track: u32, packet: *const media.MediaPacket) i32 {
    const state = stateOf(writer);
    const sys = writer.base.sys_base;
    const info = &writer.tracks[track].info;
    const out = &state.tracks[track];
    const key = packet.flags & media.MPKT_KEY != 0;
    const timescale = info.timescale;
    const delay: i64 = info.delay;
    const held = Held{
        .size = packet.size,
        .flags = packet.flags,
        .pts = ticksUp(packet.pts, timescale) + delay,
        .dts = ticksUp(packet.dts, timescale) + delay,
        .duration = ticksUp(packet.duration, timescale),
    };
    if (state.held_count != 0) {
        // A key picture begins the next fragment once the pictures have
        // one begun: the sound before the first picture goes with it.
        const next = if (state.pictures != none)
            track == state.pictures and key and state.tracks[track].held.count() != 0
        else
            packet.dts - state.first_us >= sound_fragment_us;
        if (next or state.held_bytes + packet.size > fragment_most) {
            // Its track's last packet held lasts until this one.
            if (out.held.count() != 0) out.following = held.dts;
            const result = flushFragment(writer);
            if (result != media.MERR_OK) return result;
        }
    }
    if (packet.size != 0) {
        if (!out.data.add(sys, packet.data.?[0..packet.size])) return media.MERR_NOMEMORY;
    }
    if (!out.held.append(sys, held)) return media.MERR_NOMEMORY;
    out.padding = if (packet.padding_ns > 0) @intCast(@divFloor(@as(i128, packet.padding_ns) * timescale + 500_000_000, 1_000_000_000)) else 0;
    if (state.held_count == 0) state.first_us = packet.dts;
    state.held_count += 1;
    state.held_bytes += packet.size;
    return media.MERR_OK;
}

/// What is held written, the head first if it is not; then the `mfra`,
/// and the movie's length put in its place where the file can go back.
/// What the kind holds is given back either way.
pub fn finishWriting(writer: *Writer) i32 {
    const state = stateOf(writer);
    const sys = writer.base.sys_base;
    var result = flushFragment(writer);
    if (result == media.MERR_OK and !state.head_written) result = writeHead(writer);
    if (result == media.MERR_OK) result = writeIndex(writer);
    if (result == media.MERR_OK and state.length_at != 0) {
        var length: [4]u8 = undefined;
        putBe32(&length, @intCast(@min(movieLength(writer), ~@as(u32, 0))));
        // A write function's head is gone: its length stays 0, which a
        // reader of a recording takes.
        _ = _writer.patch(writer, state.length_at, &length);
    }
    if (result == media.MERR_OK) {
        // A track whose last packet was filled up past its end presents
        // up to there: its edit's length, left 0 - to its end - where the
        // file cannot go back.
        for (writer.tracks[0..writer.track_count], state.tracks[0..writer.track_count]) |*track, *out| {
            if (out.edit_length_at == 0 or out.padding == 0 or !out.written) continue;
            var length: [4]u8 = undefined;
            putBe32(&length, @intCast(@min(scaled(presented(track, out), track.info.timescale, state.movie_timescale), ~@as(u32, 0))));
            _ = _writer.patch(writer, out.edit_length_at, &length);
        }
    }
    for (&state.tracks) |*out| {
        out.data.free(sys);
        out.held.free(sys);
        out.sorted.free(sys);
        out.entries.free(sys);
    }
    state.scratch.free(sys);
    if (result != media.MERR_OK) return result;
    return writer.failed;
}

/// The longest track's length in the movie's timescale: what it presents.
fn movieLength(writer: *Writer) u64 {
    const state = stateOf(writer);
    var longest: u64 = 0;
    for (writer.tracks[0..writer.track_count], state.tracks[0..writer.track_count]) |*track, *out| {
        if (!out.written) continue;
        longest = @max(longest, scaled(presented(track, out), track.info.timescale, state.movie_timescale));
    }
    return longest;
}

/// What a track presents, in its ticks: its length where the track says
/// it, as its edit does, else from its edit to its end, less what its
/// last packet was filled up with.
fn presented(track: *const _writer.WriterTrack, out: *const Out) u64 {
    if (track.info.length != 0) return track.info.length;
    return @intCast(@max(0, out.end - out.edit - out.padding));
}

/// `ticks` of `from` in ticks of `to`, to the nearest.
fn scaled(ticks: u64, from: u32, to: u32) u64 {
    if (from == 0) return 0;
    return @intCast((@as(u128, ticks) * to + from / 2) / from);
}

// --- a fragment ---------------------------------------------------------------------

/// The held packets written as a fragment: their times settled, the head
/// written before the first, the `moof` laid out and the `mdat` after it.
fn flushFragment(writer: *Writer) i32 {
    const state = stateOf(writer);
    const sys = writer.base.sys_base;
    if (state.held_count == 0) return writer.failed;
    for (state.tracks[0..writer.track_count]) |*out| {
        if (out.held.count() == 0) continue;
        if (!settle(sys, out, !state.head_written)) return media.MERR_NOMEMORY;
    }
    if (!state.head_written) {
        const result = writeHead(writer);
        if (result != media.MERR_OK) return result;
    }

    const moof_at = writer.position;
    var b = Boxes{ .out = &state.scratch, .sys = sys };
    state.scratch.len = 0;
    state.sequence += 1;
    const moof = b.begin("moof");
    const mfhd = b.full("mfhd", 0, 0);
    b.be32(state.sequence);
    b.end(mfhd);
    // Where each run's data offset goes, to be put in once the moof's
    // size is known.
    var offset_at: [_writer.max_tracks]usize = @splat(0);
    var traf_number: u32 = 0;
    for (state.tracks[0..writer.track_count], 0..) |*out, number| {
        const held = out.held.items();
        if (held.len == 0) continue;
        traf_number += 1;
        const traf = b.begin("traf");
        // The data lies from the moof on (default-base-is-moof).
        const tfhd = b.full("tfhd", 0, 0x020000);
        b.be32(@intCast(number + 1));
        b.end(tfhd);
        const tfdt = b.full("tfdt", 1, 0);
        b.be64(@bitCast(held[0].dts));
        b.end(tfdt);
        // Each packet's length, size, flags and how much later it is
        // shown, signed (version 1).
        const trun = b.full("trun", 1, 0x000001 | 0x000100 | 0x000200 | 0x000400 | 0x000800);
        b.be32(@intCast(held.len));
        offset_at[number] = state.scratch.len;
        b.be32(0);
        var first_key: ?usize = null;
        for (held, 0..) |one, n| {
            const key = one.flags & media.MPKT_KEY != 0;
            if (key and first_key == null) first_key = n;
            b.be32(one.run_duration);
            b.be32(one.size);
            // A key packet depends on no other; any other does, and is no
            // place to start.
            b.be32(if (key) 0x0200_0000 else 0x0101_0000);
            b.be32(@bitCast(one.run_offset));
        }
        b.end(trun);
        b.end(traf);
        if (first_key) |n| {
            const time = held[n].dts + held[n].run_offset;
            if (!out.entries.append(sys, .{ .time = @intCast(@max(0, time)), .moof = moof_at, .traf = traf_number, .sample = @intCast(n + 1) })) return media.MERR_NOMEMORY;
        }
    }
    b.end(moof);
    if (!b.ok) return media.MERR_NOMEMORY;
    var data_at: usize = state.scratch.len + 8;
    var total: usize = 0;
    for (state.tracks[0..writer.track_count], 0..) |*out, number| {
        if (out.held.count() == 0) continue;
        putBe32(state.scratch.bytes.?[offset_at[number]..][0..4], @intCast(data_at));
        data_at += out.data.len;
        total += out.data.len;
    }
    var mdat: [8]u8 = undefined;
    putBe32(mdat[0..4], @intCast(8 + total));
    @memcpy(mdat[4..8], "mdat");
    if (!_writer.put(writer, state.scratch.slice())) return writer.failed;
    if (!_writer.put(writer, &mdat)) return writer.failed;
    for (state.tracks[0..writer.track_count]) |*out| {
        if (out.held.count() == 0) continue;
        if (!_writer.put(writer, out.data.slice())) return writer.failed;
        out.data.len = 0;
        out.held.clear();
        out.written = true;
    }
    state.held_count = 0;
    state.held_bytes = 0;
    return media.MERR_OK;
}

/// A track's held packets given their lengths and how much later each is
/// shown in the run, from their own decode times - the last until the
/// packet that ended the fragment is (`following`) - or, for a track
/// whose decode times go back, from the times they are shown, in order.
/// Its first fragment decides which; before the head is written
/// (`first`) it also decides how much later the pictures are shown,
/// which the edit adds. False without the memory.
fn settle(sys: *ExecBase, out: *Out, first: bool) bool {
    const held = out.held.items();
    const following = out.following;
    out.following = null;
    var decoded = true;
    if (out.written and held[0].dts < out.last_dts) decoded = false;
    for (held[1..], held[0 .. held.len - 1]) |one, before| {
        if (one.dts < before.dts) decoded = false;
    }
    if (out.order == .unknown or (out.order == .decoded and !decoded)) {
        out.order = if (decoded) .decoded else .shown;
        out.shift = 0;
    }
    if (out.order == .decoded) {
        for (held, 0..) |*one, n| {
            const length = if (n + 1 < held.len) held[n + 1].dts - one.dts else untilFollowing(held, n, following);
            one.run_duration = @intCast(@max(0, @min(length, ~@as(u32, 0))));
            one.run_offset = @intCast(@max(-0x8000_0000, @min(one.pts - one.dts, 0x7FFF_FFFF)));
        }
        const last = held[held.len - 1];
        out.last_dts = last.dts;
        out.end = last.dts + last.run_duration;
        return true;
    }

    // Decoded at the times shown, in order: the shown times sorted.
    out.sorted.clear();
    for (held) |one| {
        if (!out.sorted.append(sys, one.pts)) return false;
    }
    const sorted = out.sorted.items();
    sortTimes(sorted);
    if (first and !out.written) {
        // As much later shown as the deepest picture waits for its turn.
        var shift: i64 = 0;
        for (held, sorted) |one, at| shift = @max(shift, at - one.pts);
        out.shift = shift;
        out.edit += shift;
        out.next_dts = sorted[0];
    }
    var dts = if (out.written) out.next_dts else sorted[0];
    for (held, 0..) |*one, n| {
        const length = if (n + 1 < held.len) sorted[n + 1] - sorted[n] else lastLength(held, n);
        one.dts = dts;
        one.run_duration = @intCast(@max(0, @min(length, ~@as(u32, 0))));
        one.run_offset = @intCast(@max(-0x8000_0000, @min(one.pts + out.shift - dts, 0x7FFF_FFFF)));
        dts += one.run_duration;
    }
    out.next_dts = dts;
    out.last_dts = held[held.len - 1].dts;
    out.end = dts;
    return true;
}

/// The last held packet's length: until the packet after it is decoded,
/// where one came, else `lastLength`.
fn untilFollowing(held: []const Held, n: usize, following: ?i64) i64 {
    if (following) |next| {
        if (next > held[n].dts) return next - held[n].dts;
    }
    return lastLength(held, n);
}

/// The last held packet's length: its own, else the one before's.
fn lastLength(held: []const Held, n: usize) i64 {
    if (held[n].duration > 0) return held[n].duration;
    if (n > 0) return held[n].dts - held[n - 1].dts;
    return 0;
}

/// Times put in order, smallest first: Shell's sort, a fragment's
/// pictures being a few hundred.
fn sortTimes(times: []i64) void {
    var gap = times.len / 2;
    while (gap > 0) : (gap /= 2) {
        var at = gap;
        while (at < times.len) : (at += 1) {
            const value = times[at];
            var into = at;
            while (into >= gap and times[into - gap] > value) : (into -= gap) times[into] = times[into - gap];
            times[into] = value;
        }
    }
}

// --- the head -----------------------------------------------------------------------

/// The `ftyp` and the `moov`, written.
fn writeHead(writer: *Writer) i32 {
    const state = stateOf(writer);
    const sys = writer.base.sys_base;
    state.head_written = true;
    state.movie_timescale = movieTimescale(writer);
    var b = Boxes{ .out = &state.scratch, .sys = sys };
    state.scratch.len = 0;

    const ftyp = b.begin("ftyp");
    b.bytes("isom");
    b.be32(0x200);
    b.bytes("isomiso6iso2mp41");
    for (writer.tracks[0..writer.track_count]) |*track| {
        if (track.info.codec == media.MCODEC_H264) b.bytes("avc1");
        if (track.info.codec == media.MCODEC_AV1) b.bytes("av01");
    }
    b.end(ftyp);

    const moov = b.begin("moov");
    const mvhd = b.full("mvhd", 0, 0);
    b.be32(0);
    b.be32(0);
    b.be32(state.movie_timescale);
    const length_at = state.scratch.len;
    b.be32(0);
    b.be32(0x0001_0000);
    b.be16(0x0100);
    b.zeros(10);
    matrix(&b);
    b.zeros(24);
    b.be32(writer.track_count + 1);
    b.end(mvhd);
    for (0..writer.track_count) |number| trak(writer, &b, @intCast(number));
    const mvex = b.begin("mvex");
    for (0..writer.track_count) |number| {
        const trex = b.full("trex", 0, 0);
        b.be32(@intCast(number + 1));
        b.be32(1);
        b.be32(0);
        b.be32(0);
        b.be32(0);
        b.end(trex);
    }
    b.end(mvex);
    tags(writer, &b);
    b.end(moov);
    if (!b.ok) return media.MERR_NOMEMORY;
    state.length_at = writer.position + length_at;
    for (state.tracks[0..writer.track_count]) |*out| {
        if (out.edit_length_at != 0) out.edit_length_at += writer.position;
    }
    if (!_writer.put(writer, state.scratch.slice())) return writer.failed;
    return media.MERR_OK;
}

/// The movie's timescale: its first sound's, so that an edit says the
/// length of its sound to the sample, else its first picture's.
fn movieTimescale(writer: *const Writer) u32 {
    for (writer.tracks[0..writer.track_count]) |*track| {
        if (track.info.kind == media.MTRACK_AUDIO) return track.info.timescale;
    }
    for (writer.tracks[0..writer.track_count]) |*track| {
        if (track.info.kind == media.MTRACK_VIDEO) return track.info.timescale;
    }
    return 1000;
}

/// The matrix that leaves a picture as it is.
fn matrix(b: *Boxes) void {
    for ([_]u32{ 0x0001_0000, 0, 0, 0, 0x0001_0000, 0, 0, 0, 0x4000_0000 }) |word| b.be32(word);
}

/// A track's `trak`.
fn trak(writer: *Writer, b: *Boxes, number: u32) void {
    const state = stateOf(writer);
    const info = &writer.tracks[number].info;
    const out = &state.tracks[number];
    const pictures = info.kind == media.MTRACK_VIDEO;
    const box = b.begin("trak");

    const tkhd = b.full("tkhd", 0, 3);
    b.be32(0);
    b.be32(0);
    b.be32(number + 1);
    b.be32(0);
    b.be32(0);
    b.zeros(8);
    b.be16(0);
    b.be16(if (pictures) 0 else 1);
    b.be16(if (pictures) 0 else 0x0100);
    b.be16(0);
    matrix(b);
    // The size coded: the clean aperture in the sample entry crops it.
    b.be32(if (pictures) (info.width + info.crop_left + info.crop_right) << 16 else 0);
    b.be32(if (pictures) (info.height + info.crop_top + info.crop_bottom) << 16 else 0);
    b.end(tkhd);

    if (out.edit != 0) {
        // Presenting starts past the priming - and the pictures' wait -
        // for the track's length, where it is known, else to its end.
        const edts = b.begin("edts");
        const elst = b.full("elst", 0, 0);
        b.be32(1);
        // Where the length is not known yet, its place in the head, which
        // writeHead makes the file's.
        if (info.length == 0) out.edit_length_at = b.out.len;
        b.be32(@intCast(@min(scaled(info.length, info.timescale, state.movie_timescale), ~@as(u32, 0))));
        b.be32(@intCast(@min(out.edit, 0x7FFF_FFFF)));
        b.be32(0x0001_0000);
        b.end(elst);
        b.end(edts);
    }

    const mdia = b.begin("mdia");
    const mdhd = b.full("mdhd", 0, 0);
    b.be32(0);
    b.be32(0);
    b.be32(info.timescale);
    b.be32(0);
    b.be16(language(&info.language));
    b.be16(0);
    b.end(mdhd);
    const hdlr = b.full("hdlr", 0, 0);
    b.be32(0);
    b.bytes(if (pictures) "vide" else "soun");
    b.zeros(12);
    const name = nameOf(&info.name);
    b.bytes(if (name.len != 0) name else if (pictures) "VideoHandler" else "SoundHandler");
    b.zeros(1);
    b.end(hdlr);

    const minf = b.begin("minf");
    if (pictures) {
        const vmhd = b.full("vmhd", 0, 1);
        b.zeros(8);
        b.end(vmhd);
    } else {
        const smhd = b.full("smhd", 0, 0);
        b.zeros(4);
        b.end(smhd);
    }
    const dinf = b.begin("dinf");
    const dref = b.full("dref", 0, 0);
    b.be32(1);
    const url = b.full("url ", 0, 1);
    b.end(url);
    b.end(dref);
    b.end(dinf);
    const stbl = b.begin("stbl");
    const stsd = b.full("stsd", 0, 0);
    b.be32(1);
    sampleEntry(b, info);
    b.end(stsd);
    for ([_]*const [4]u8{ "stts", "stsc", "stco" }) |table| {
        const empty = b.full(table, 0, 0);
        b.be32(0);
        b.end(empty);
    }
    const stsz = b.full("stsz", 0, 0);
    b.be32(0);
    b.be32(0);
    b.end(stsz);
    b.end(stbl);
    b.end(minf);
    b.end(mdia);
    b.end(box);
}

/// A track's sample entry: the picture's or the sound's fields, and its
/// codec's box with the setup in it.
fn sampleEntry(b: *Boxes, info: *const media.MediaTrack) void {
    const format = entryOf(info.codec);
    var letters: [4]u8 = undefined;
    putBe32(&letters, format);
    const setup: []const u8 = if (info.config) |config| config[0..info.config_size] else &.{};
    const entry = b.begin(&letters);
    b.zeros(6);
    b.be16(1);
    if (info.kind == media.MTRACK_VIDEO) {
        b.zeros(16);
        b.be16(@truncate(info.width + info.crop_left + info.crop_right));
        b.be16(@truncate(info.height + info.crop_top + info.crop_bottom));
        b.be32(0x0048_0000);
        b.be32(0x0048_0000);
        b.be32(0);
        b.be16(1);
        b.zeros(32);
        b.be16(0x0018);
        b.be16(0xFFFF);
        switch (info.codec) {
            media.MCODEC_H264 => b.whole("avcC", setup),
            media.MCODEC_H265 => b.whole("hvcC", setup),
            media.MCODEC_AV1 => b.whole("av1C", setup),
            else => {},
        }
        colours(b, info);
        aperture(b, info);
    } else {
        b.zeros(8);
        b.be16(@truncate(@max(info.channels, 1)));
        b.be16(@truncate(if (info.bits != 0) info.bits else 16));
        b.be16(0);
        b.be16(0);
        // Rates past 16 bits are the media header's timescale alone.
        b.be32(if (info.rate <= 0xFFFF) info.rate << 16 else 0);
        switch (info.codec) {
            media.MCODEC_AAC => elementary(b, 0x40, info, setup),
            media.MCODEC_MP3 => elementary(b, 0x6B, info, setup),
            media.MCODEC_OPUS => b.whole("dOps", setup),
            media.MCODEC_FLAC => {
                const dfla = b.full("dfLa", 0, 0);
                b.bytes(setup);
                b.end(dfla);
            },
            media.MCODEC_ALAC => {
                const alac = b.full("alac", 0, 0);
                b.bytes(setup);
                b.end(alac);
            },
            else => {},
        }
    }
    b.end(entry);
}

/// What a picture's numbers mean, where the track says (`colr`, nclx),
/// and its brightest pixel (`clli`).
fn colours(b: *Boxes, info: *const media.MediaTrack) void {
    if (info.matrix != 2 or info.transfer != 2 or info.primaries != 2 or info.range != 0) {
        const colr = b.begin("colr");
        b.bytes("nclx");
        b.be16(info.primaries);
        b.be16(info.transfer);
        b.be16(info.matrix);
        b.byte(if (info.range == 2) 0x80 else 0);
        b.end(colr);
    }
    if (info.peak != 0) {
        const clli = b.begin("clli");
        b.be16(info.peak);
        b.be16(0);
        b.end(clli);
    }
}

/// A cropped picture's pixels said square (`pasp`) - its AV1 frames'
/// render size is the part shown, which a decoder sets against the
/// frame size for the shape of a pixel where the container says none -
/// and the part shown (`clap`): its width and height, and how far its
/// centre lies from the whole picture's - half the difference of the
/// crops on the two sides, in halves.
fn aperture(b: *Boxes, info: *const media.MediaTrack) void {
    if (info.crop_left == 0 and info.crop_top == 0 and info.crop_right == 0 and info.crop_bottom == 0) return;
    const pasp = b.begin("pasp");
    b.be32(1);
    b.be32(1);
    b.end(pasp);
    const clap = b.begin("clap");
    b.be32(info.width);
    b.be32(1);
    b.be32(info.height);
    b.be32(1);
    b.be32(@bitCast(@as(i32, @intCast(info.crop_left)) - @as(i32, @intCast(info.crop_right))));
    b.be32(2);
    b.be32(@bitCast(@as(i32, @intCast(info.crop_top)) - @as(i32, @intCast(info.crop_bottom))));
    b.be32(2);
    b.end(clap);
}

/// An `esds`: the elementary stream's descriptor, its decoder's config -
/// what codec, its buffer and rates - and the codec's own setup in that.
fn elementary(b: *Boxes, object: u8, info: *const media.MediaTrack, setup: []const u8) void {
    const esds = b.full("esds", 0, 0);
    const specific: u32 = if (setup.len != 0) 5 + @as(u32, @intCast(setup.len)) else 0;
    const config: u32 = 13 + specific;
    descriptor(b, 0x03, 3 + 5 + config + 5 + 1);
    b.be16(0);
    b.byte(0);
    descriptor(b, 0x04, config);
    b.byte(object);
    b.byte(0x15);
    const buffer = @min(info.max_packet, 0xFF_FFFF);
    b.byte(@truncate(buffer >> 16));
    b.be16(@truncate(buffer));
    b.be32(info.bitrate);
    b.be32(info.bitrate);
    if (setup.len != 0) {
        descriptor(b, 0x05, @intCast(setup.len));
        b.bytes(setup);
    }
    descriptor(b, 0x06, 1);
    b.byte(0x02);
    b.end(esds);
}

/// A descriptor's tag and its length, in four bytes of seven bits.
fn descriptor(b: *Boxes, tag: u8, length: u32) void {
    b.byte(tag);
    b.byte(0x80 | @as(u8, @truncate(length >> 21 & 0x7F)));
    b.byte(0x80 | @as(u8, @truncate(length >> 14 & 0x7F)));
    b.byte(0x80 | @as(u8, @truncate(length >> 7 & 0x7F)));
    b.byte(@truncate(length & 0x7F));
}

/// ISO 639-2's three letters packed in five bits each; "und" for one
/// that is not three small letters.
fn language(code: *const [4]u8) u16 {
    for (code[0..3]) |letter| {
        if (letter < 'a' or letter > 'z') return 0x55C4;
    }
    return @as(u16, code[0] - 0x60) << 10 | @as(u16, code[1] - 0x60) << 5 | (code[2] - 0x60);
}

/// A NUL-terminated name's bytes.
fn nameOf(name: []const u8) []const u8 {
    var length: usize = 0;
    while (length < name.len and name[length] != 0) length += 1;
    return name[0..length];
}

/// The file's tags, as iTunes's items in `udta`/`meta`/`ilst`.
fn tags(writer: *Writer, b: *Boxes) void {
    const kept = &writer.tags;
    const texts = [_]struct { letters: *const [4]u8, text: []const u8 }{
        .{ .letters = "\xA9nam", .text = nameOf(&kept.title) },
        .{ .letters = "\xA9ART", .text = nameOf(&kept.artist) },
        .{ .letters = "\xA9alb", .text = nameOf(&kept.album) },
        .{ .letters = "aART", .text = nameOf(&kept.album_artist) },
        .{ .letters = "\xA9wrt", .text = nameOf(&kept.composer) },
        .{ .letters = "\xA9gen", .text = nameOf(&kept.genre) },
        .{ .letters = "\xA9cmt", .text = nameOf(&kept.comment) },
    };
    var any = kept.year != 0 or kept.track != 0;
    for (texts) |one| any = any or one.text.len != 0;
    if (!any) return;
    const udta = b.begin("udta");
    const meta = b.full("meta", 0, 0);
    const hdlr = b.full("hdlr", 0, 0);
    b.be32(0);
    b.bytes("mdirappl");
    b.zeros(9);
    b.end(hdlr);
    const ilst = b.begin("ilst");
    for (texts) |one| {
        if (one.text.len != 0) item(b, one.letters, 1, one.text);
    }
    if (kept.year != 0) {
        var digits: [4]u8 = undefined;
        var year = @min(kept.year, 9999);
        var at: usize = 4;
        while (at > 0) {
            at -= 1;
            digits[at] = @intCast('0' + year % 10);
            year /= 10;
        }
        item(b, "\xA9day", 1, &digits);
    }
    if (kept.track != 0) {
        var number: [8]u8 = @splat(0);
        _writer.putBe16(number[2..4], @truncate(kept.track));
        _writer.putBe16(number[4..6], @truncate(kept.tracks));
        item(b, "trkn", 0, &number);
    }
    b.end(ilst);
    b.end(meta);
    b.end(udta);
}

/// An item: its box, and its value in a `data` box of its type.
fn item(b: *Boxes, letters: *const [4]u8, kind_of_data: u32, value: []const u8) void {
    const box = b.begin(letters);
    const data = b.begin("data");
    b.be32(kind_of_data);
    b.be32(0);
    b.bytes(value);
    b.end(data);
    b.end(box);
}

// --- the index at the end -----------------------------------------------------------

/// The `mfra`: for each track the first key packet of each fragment -
/// when it is shown, where its fragment begins, its `traf` and its place
/// in the run, each in four bytes - and the `mfro` that says how long it
/// is, last in the file.
fn writeIndex(writer: *Writer) i32 {
    const state = stateOf(writer);
    var b = Boxes{ .out = &state.scratch, .sys = writer.base.sys_base };
    state.scratch.len = 0;
    const mfra = b.begin("mfra");
    for (state.tracks[0..writer.track_count], 0..) |*out, number| {
        const tfra = b.full("tfra", 1, 0);
        b.be32(@intCast(number + 1));
        b.be32(0x3F);
        const entries = out.entries.items();
        b.be32(@intCast(entries.len));
        for (entries) |entry| {
            b.be64(entry.time);
            b.be64(entry.moof);
            b.be32(entry.traf);
            b.be32(1);
            b.be32(entry.sample);
        }
        b.end(tfra);
    }
    const mfro = b.full("mfro", 0, 0);
    b.be32(@intCast(state.scratch.len - mfra + 4));
    b.end(mfro);
    b.end(mfra);
    if (!b.ok) return media.MERR_NOMEMORY;
    if (!_writer.put(writer, state.scratch.slice())) return writer.failed;
    return media.MERR_OK;
}

// --- laying out boxes ---------------------------------------------------------------

/// A box's kind from its four letters.
fn kind(comptime letters: *const [4]u8) u32 {
    return @as(u32, letters[0]) << 24 | @as(u32, letters[1]) << 16 | @as(u32, letters[2]) << 8 | letters[3];
}

/// Boxes laid out in a growing block: each begun with room for its size,
/// which its end puts in. `ok` is false once the memory ran out.
const Boxes = struct {
    out: *Grown,
    sys: *ExecBase,
    ok: bool = true,

    fn bytes(b: *Boxes, data: []const u8) void {
        if (b.ok and !b.out.add(b.sys, data)) b.ok = false;
    }

    fn zeros(b: *Boxes, count: usize) void {
        const nothing: [32]u8 = @splat(0);
        var left = count;
        while (left > 0) {
            const piece = @min(left, nothing.len);
            b.bytes(nothing[0..piece]);
            left -= piece;
        }
    }

    fn byte(b: *Boxes, value: u8) void {
        b.bytes(&[_]u8{value});
    }

    fn be16(b: *Boxes, value: u16) void {
        var word: [2]u8 = undefined;
        _writer.putBe16(&word, value);
        b.bytes(&word);
    }

    fn be32(b: *Boxes, value: u32) void {
        var word: [4]u8 = undefined;
        putBe32(&word, value);
        b.bytes(&word);
    }

    fn be64(b: *Boxes, value: u64) void {
        var word: [8]u8 = undefined;
        _writer.putBe64(&word, value);
        b.bytes(&word);
    }

    /// A box begun: where it starts.
    fn begin(b: *Boxes, letters: *const [4]u8) usize {
        const at = b.out.len;
        b.be32(0);
        b.bytes(letters);
        return at;
    }

    /// A full box begun, its version and flags after its kind.
    fn full(b: *Boxes, letters: *const [4]u8, version: u8, flags: u24) usize {
        const at = b.begin(letters);
        b.be32(@as(u32, version) << 24 | flags);
        return at;
    }

    /// A box whose body is `body`, whole.
    fn whole(b: *Boxes, letters: *const [4]u8, body: []const u8) void {
        const at = b.begin(letters);
        b.bytes(body);
        b.end(at);
    }

    /// The box begun at `at` ended: its size put in.
    fn end(b: *Boxes, at: usize) void {
        if (!b.ok) return;
        putBe32(b.out.bytes.?[at..][0..4], @intCast(b.out.len - at));
    }
};
