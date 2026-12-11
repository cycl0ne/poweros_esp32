// SPDX-License-Identifier: MIT
//! An MP4 in fragments read: the packets that `moof` boxes describe,
//! after those - if any - of the sample tables.
//!
//! **A fragment** is a `moof` and the data it points into, mostly the
//! `mdat` right after it. For each track it holds a `traf`: its header
//! (`tfhd`: the track, where the data is counted from, the length, size
//! and flags its packets have where its runs do not say), the decode time
//! it starts at (`tfdt`), and runs (`trun`) of packets, each run with
//! where its data begins and, as its flags say, each packet's length,
//! size, flags and how much later it is shown. What neither says is the
//! track's default in the `moov`'s `mvex` (`trex`).
//!
//! **At open** every fragment is walked once, its `moof` read: for each
//! track a list of its fragments - where the `moof` is, which `traf` of
//! it, the track's packet it starts with and how many it has, its decode
//! time, the time of its first key packet - and the track's totals: how
//! many packets, how long, how many bytes, the largest. That list is the
//! track's index for seeking - the `mfra` at the end, where there is one,
//! is not needed - and a fragment whose packets the file does not hold
//! to the end, a file cut off, counts only those it holds.
//!
//! **Reading**, a track's fragment is read when the cursor comes to it:
//! its `moof` again, the track's `traf` in it turned into a list of its
//! packets - where each lies, its size, length, flags and offset - and
//! the packets handed out of that list. A file in fragments is read where
//! it lies; through a read function it is not.

const sdk = @import("sdk");
const exec = sdk.exec;
const media = sdk.media;
const ExecBase = sdk.interface.exec.ExecBase;
const _file = @import("../file/_file.zig");
const File = _file.File;
const Track = _file.Track;
const be32 = _file.be32;
const be64 = _file.be64;
const mp4 = @import("_mp4.zig");
const packets = @import("packets.zig");
const kind = mp4.kind;

/// The largest `moof` read: one of a long fragment of many tracks holds a
/// few hundred kilobytes.
const max_moof: u64 = 16 * 1024 * 1024;

/// What a track's packets have where a fragment does not say.
pub const Defaults = struct {
    duration: u32 = 0,
    size: u32 = 0,
    flags: u32 = 0,
};

/// A fragment of a track: where its `moof` begins and how long it is,
/// which `traf` of it is the track's, the track's packet it starts with
/// - counted after the sample tables' - and how many it holds, its
/// decode time, and the decode time of its first key packet (`keyed`
/// false when it has none).
pub const Fragment = struct {
    moof: u64,
    moof_size: u32,
    traf: u32,
    first: u32,
    count: u32,
    dts: u64,
    key_dts: u64,
    keyed: bool,
};

/// A packet of a fragment: where it lies, its size, how long it lasts,
/// how much later it is shown than decoded, its flags.
pub const Sample = struct {
    offset: u64,
    size: u32,
    duration: u32,
    shown: i32,
    flags: u32,
};

/// What the kind keeps of a track in fragments: its defaults, its list of
/// fragments, and the fragment being read - which, its packets, the next
/// of them and its decode time - and the `moof` it was read from.
pub const Fragments = struct {
    defaults: Defaults = .{},
    list: ?[*]Fragment = null,
    count: u32 = 0,
    room: u32 = 0,
    /// The next fragment to be read; the packets of the one read, the
    /// next of them, and its decode time.
    next_fragment: u32 = 0,
    samples: ?[*]Sample = null,
    sample_room: u32 = 0,
    sample_count: u32 = 0,
    next_sample: u32 = 0,
    dts: u64 = 0,
    moof: ?[*]u8 = null,
    moof_room: u32 = 0,
    /// Whether any packet is shown later than it is decoded.
    shown_later: bool = false,
};

/// A flag of a packet: not one a decoder can start at.
const non_sync: u32 = 0x0001_0000;

fn grow(sys: *ExecBase, memory: *?*anyopaque, room: *u32, length: usize, wanted: u32) bool {
    if (wanted <= room.*) return true;
    var fresh_room: u32 = @max(room.* * 2, 16);
    while (fresh_room < wanted) fresh_room *= 2;
    const fresh: [*]u8 = @ptrCast(sys.AllocVec(@as(u32, @intCast(length)) * fresh_room, exec.MEMF_ANY) orelse return false);
    if (memory.*) |old| {
        const bytes: [*]const u8 = @ptrCast(old);
        @memcpy(fresh[0 .. length * room.*], bytes[0 .. length * room.*]);
        sys.FreeVec(old);
    }
    memory.* = fresh;
    room.* = fresh_room;
    return true;
}

/// The memory a track's fragments hold given back.
pub fn free(sys: *ExecBase, frag: *Fragments) void {
    if (frag.list) |list| sys.FreeVec(list);
    if (frag.samples) |samples| sys.FreeVec(samples);
    if (frag.moof) |moof| sys.FreeVec(moof);
    frag.* = .{};
}

// --- a traf walked --------------------------------------------------------------------

/// The packets of a `traf`, one after the other.
const Walk = struct {
    runs: mp4.Boxes,
    track_id: u32,
    defaults: Defaults,
    base: u64,
    /// The decode time `tfdt` says, if it does.
    start: ?u64 = null,
    /// The run being walked: its entries, its flags, the packets left,
    /// the first one's flags where the run says them.
    entries: []const u8 = &.{},
    run_flags: u32 = 0,
    left: u32 = 0,
    first_flags: ?u32 = null,
    /// Where the next packet's data begins; whether a run was begun.
    at: u64 = 0,
    begun: bool = false,

    /// The walk of `traf`, its data counted from `implicit` where its
    /// header says nothing and it is not counted from the `moof`; the
    /// defaults of the track the header names from `defaultsOf`. Null for
    /// a `traf` without a header.
    fn begin(traf: []const u8, moof_at: u64, implicit: u64, defaults_of: *const fn (*const anyopaque, u32) Defaults, context: *const anyopaque) ?Walk {
        const tfhd = mp4.child(traf, kind("tfhd")) orelse return null;
        if (tfhd.len < 8) return null;
        const flags = be32(tfhd[0..4]) & 0xFF_FFFF;
        const track_id = be32(tfhd[4..8]);
        var defaults = defaults_of(context, track_id);
        var at: usize = 8;
        var base: u64 = if (flags & 0x02_0000 != 0) moof_at else implicit;
        if (flags & 0x01 != 0) {
            if (tfhd.len < at + 8) return null;
            base = be64(tfhd[at..][0..8]);
            at += 8;
        }
        if (flags & 0x02 != 0) at += 4;
        if (flags & 0x08 != 0) {
            if (tfhd.len < at + 4) return null;
            defaults.duration = be32(tfhd[at..][0..4]);
            at += 4;
        }
        if (flags & 0x10 != 0) {
            if (tfhd.len < at + 4) return null;
            defaults.size = be32(tfhd[at..][0..4]);
            at += 4;
        }
        if (flags & 0x20 != 0) {
            if (tfhd.len < at + 4) return null;
            defaults.flags = be32(tfhd[at..][0..4]);
            at += 4;
        }
        // A fragment of no time.
        if (flags & 0x01_0000 != 0) defaults.duration = 0;
        var walk = Walk{ .runs = .{ .rest = traf }, .track_id = track_id, .defaults = defaults, .base = base, .at = base };
        if (mp4.child(traf, kind("tfdt"))) |tfdt| {
            if (tfdt.len >= 12 and tfdt[0] == 1) {
                walk.start = be64(tfdt[4..12]);
            } else if (tfdt.len >= 8) {
                walk.start = be32(tfdt[4..8]);
            }
        }
        return walk;
    }

    /// The next run begun: false when there is none.
    fn nextRun(walk: *Walk) bool {
        while (walk.runs.next()) |box| {
            if (box.kind != kind("trun") or box.body.len < 8) continue;
            const body = box.body;
            const flags = be32(body[0..4]) & 0xFF_FFFF;
            const count = be32(body[4..8]);
            var at: usize = 8;
            if (flags & 0x01 != 0) {
                if (body.len < at + 4) continue;
                const offset: i32 = @bitCast(be32(body[at..][0..4]));
                walk.at = @intCast(@max(0, @as(i64, @intCast(walk.base)) + offset));
                at += 4;
            } else if (!walk.begun) {
                walk.at = walk.base;
            }
            walk.first_flags = null;
            if (flags & 0x04 != 0) {
                if (body.len < at + 4) continue;
                walk.first_flags = be32(body[at..][0..4]);
                at += 4;
            }
            var each: usize = 0;
            for ([_]u32{ 0x100, 0x200, 0x400, 0x800 }) |bit| {
                if (flags & bit != 0) each += 4;
            }
            const room = if (each == 0) count else @min(count, (body.len - at) / each);
            walk.entries = body[at..];
            walk.run_flags = flags;
            walk.left = @intCast(room);
            walk.begun = true;
            if (walk.left != 0) return true;
        }
        return false;
    }

    /// The next packet, or null after the last.
    fn next(walk: *Walk) ?Sample {
        while (walk.left == 0) {
            if (!walk.nextRun()) return null;
        }
        var sample = Sample{ .offset = walk.at, .size = walk.defaults.size, .duration = walk.defaults.duration, .shown = 0, .flags = walk.defaults.flags };
        if (walk.first_flags) |flags| sample.flags = flags;
        walk.first_flags = null;
        var at: usize = 0;
        const flags = walk.run_flags;
        if (flags & 0x100 != 0) {
            sample.duration = be32(walk.entries[at..][0..4]);
            at += 4;
        }
        if (flags & 0x200 != 0) {
            sample.size = be32(walk.entries[at..][0..4]);
            at += 4;
        }
        if (flags & 0x400 != 0) {
            sample.flags = be32(walk.entries[at..][0..4]);
            at += 4;
        }
        if (flags & 0x800 != 0) {
            sample.shown = @bitCast(be32(walk.entries[at..][0..4]));
            at += 4;
        }
        walk.entries = walk.entries[at..];
        walk.left -= 1;
        walk.at += sample.size;
        return sample;
    }
};

/// The trafs of a `moof`, each walked: where the data of one without a
/// base of its own begins is where the one before it ended.
const Trafs = struct {
    boxes: mp4.Boxes,
    moof_at: u64,
    implicit: u64,
    number: u32 = 0,
    defaults_of: *const fn (*const anyopaque, u32) Defaults,
    context: *const anyopaque,

    fn init(moof: []const u8, moof_at: u64, defaults_of: *const fn (*const anyopaque, u32) Defaults, context: *const anyopaque) Trafs {
        return .{ .boxes = .{ .rest = moof }, .moof_at = moof_at, .implicit = moof_at, .defaults_of = defaults_of, .context = context };
    }

    /// The next traf's walk and its number in the `moof`, from 0.
    fn next(trafs: *Trafs, number: *u32) ?Walk {
        while (trafs.boxes.next()) |box| {
            if (box.kind != kind("traf")) continue;
            const walk = Walk.begin(box.body, trafs.moof_at, trafs.implicit, trafs.defaults_of, trafs.context) orelse {
                trafs.number += 1;
                continue;
            };
            number.* = trafs.number;
            trafs.number += 1;
            // Its data's end, for the next one: walked on a copy.
            var ahead = walk;
            while (ahead.next()) |_| {}
            trafs.implicit = ahead.at;
            return walk;
        }
        return null;
    }
};

/// The defaults of the track numbered `track_id` in the file, from its
/// `trex`.
fn defaultsOfFile(context: *const anyopaque, track_id: u32) Defaults {
    const file: *const File = @ptrCast(@alignCast(context));
    for (file.tracks[0..file.track_count]) |*track| {
        if (track.info.id == track_id) return mp4.own(track).frag.defaults;
    }
    return .{};
}

// --- the walk at open -------------------------------------------------------------------

/// The `mvex`'s defaults given to the tracks, and every fragment from
/// `from` on walked: each track's list made and its totals counted - its
/// packets, the end of its decode times, its bytes and its largest packet
/// into `totals`. MERR_UNSUPPORTED through a read function.
pub fn scan(file: *File, mvex: []const u8, from: u64, totals: []Totals) i32 {
    const sys = file.base.sys_base;
    if (!_file.seekable(file)) return media.MERR_UNSUPPORTED;
    var boxes = mp4.Boxes{ .rest = mvex };
    while (boxes.next()) |box| {
        if (box.kind != kind("trex") or box.body.len < 24) continue;
        const track_id = be32(box.body[4..8]);
        for (file.tracks[0..file.track_count]) |*track| {
            if (track.info.id != track_id) continue;
            mp4.own(track).frag.defaults = .{
                .duration = be32(box.body[12..16]),
                .size = be32(box.body[16..20]),
                .flags = be32(box.body[20..24]),
            };
        }
    }

    var moof: ?[*]u8 = null;
    var moof_room: u32 = 0;
    defer if (moof) |memory| sys.FreeVec(memory);
    var at = from;
    var header: [16]u8 = undefined;
    var result: i32 = media.MERR_OK;
    while (file.size == 0 or at + 8 <= file.size) {
        if (!_file.readAt(file, at, header[0..8])) break;
        var size: u64 = be32(header[0..4]);
        var head: u64 = 8;
        if (size == 1) {
            if (!_file.readAt(file, at + 8, header[8..16])) break;
            size = be64(header[8..16]);
            head = 16;
        } else if (size == 0) {
            size = file.size -| at;
        }
        if (size < head) break;
        if (be32(header[4..8]) == kind("moof")) {
            // A moof the file does not hold whole ends the fragments.
            if (size > max_moof or (file.size != 0 and at + size > file.size)) break;
            const length: u32 = @intCast(size);
            if (length > moof_room) {
                if (moof) |memory| sys.FreeVec(memory);
                moof = @ptrCast(sys.AllocVec(length, exec.MEMF_ANY) orelse {
                    moof = null;
                    moof_room = 0;
                    result = media.MERR_NOMEMORY;
                    break;
                });
                moof_room = length;
            }
            if (!_file.readAt(file, at, moof.?[0..length])) break;
            result = takeMoof(file, moof.?[@intCast(head)..length], at, length, totals);
            if (result != media.MERR_OK) break;
        }
        at += size;
    }
    return result;
}

/// What the walk at open counts of a track.
pub const Totals = struct {
    packets: u32 = 0,
    end: u64 = 0,
    bytes: u64 = 0,
    largest: u32 = 0,
};

/// A `moof`'s trafs each put on its track's list, with the packets of it
/// the file holds.
fn takeMoof(file: *File, moof: []const u8, moof_at: u64, moof_size: u32, totals: []Totals) i32 {
    const sys = file.base.sys_base;
    var trafs = Trafs.init(moof, moof_at, defaultsOfFile, file);
    var number: u32 = 0;
    while (trafs.next(&number)) |found| {
        var walk = found;
        const index = trackIndex(file, walk.track_id) orelse continue;
        const track = &file.tracks[index];
        const frag = &mp4.own(track).frag;
        const total = &totals[index];
        const sound = track.info.kind == media.MTRACK_AUDIO;
        var dts = walk.start orelse total.end;
        const entry_dts = dts;
        var count: u32 = 0;
        var key_dts: u64 = 0;
        var keyed = false;
        while (walk.next()) |sample| {
            if (file.size != 0 and sample.offset + sample.size > file.size) break;
            if (!keyed and (sound or sample.flags & non_sync == 0)) {
                keyed = true;
                key_dts = dts;
            }
            if (sample.shown != 0) frag.shown_later = true;
            total.bytes += sample.size;
            total.largest = @max(total.largest, sample.size);
            dts += sample.duration;
            count += 1;
        }
        if (count == 0) continue;
        const entry = Fragment{
            .moof = moof_at,
            .moof_size = moof_size,
            .traf = number,
            .first = mp4.own(track).tables.samples + total.packets,
            .count = count,
            .dts = entry_dts,
            .key_dts = key_dts,
            .keyed = keyed,
        };
        var memory: ?*anyopaque = frag.list;
        if (!grow(sys, &memory, &frag.room, @sizeOf(Fragment), frag.count + 1)) return media.MERR_NOMEMORY;
        frag.list = @ptrCast(@alignCast(memory));
        frag.list.?[frag.count] = entry;
        frag.count += 1;
        total.packets += count;
        total.end = dts;
    }
    return media.MERR_OK;
}

/// The track of the file numbered `track_id`.
fn trackIndex(file: *const File, track_id: u32) ?usize {
    for (file.tracks[0..file.track_count], 0..) |*track, n| {
        if (track.info.id == track_id) return n;
    }
    return null;
}

// --- reading ----------------------------------------------------------------------------

/// Fragment `n` of the track made the one being read: its `moof` read,
/// the track's `traf` in it turned into the list of its packets.
fn load(file: *File, t: *Track, n: u32) i32 {
    const sys = file.base.sys_base;
    const frag = &mp4.own(t).frag;
    const entry = frag.list.?[n];
    if (entry.moof_size > frag.moof_room) {
        if (frag.moof) |old| sys.FreeVec(old);
        frag.moof = @ptrCast(sys.AllocVec(entry.moof_size, exec.MEMF_ANY) orelse {
            frag.moof = null;
            frag.moof_room = 0;
            return media.MERR_NOMEMORY;
        });
        frag.moof_room = entry.moof_size;
    }
    sys.ObtainSemaphore(&file.lock);
    const whole = _file.readAt(file, entry.moof, frag.moof.?[0..entry.moof_size]);
    sys.ReleaseSemaphore(&file.lock);
    if (!whole) return media.MERR_READ;
    const bytes = frag.moof.?[0..entry.moof_size];
    const head: usize = if (be32(bytes[0..4]) == 1) 16 else 8;
    var memory: ?*anyopaque = frag.samples;
    if (!grow(sys, &memory, &frag.sample_room, @sizeOf(Sample), entry.count)) return media.MERR_NOMEMORY;
    frag.samples = @ptrCast(@alignCast(memory));
    var trafs = Trafs.init(bytes[head..], entry.moof, defaultsOfFile, file);
    var number: u32 = 0;
    while (trafs.next(&number)) |found| {
        if (number != entry.traf) continue;
        var walk = found;
        var count: u32 = 0;
        while (walk.next()) |sample| {
            if (count == entry.count) break;
            frag.samples.?[count] = sample;
            count += 1;
        }
        if (count != entry.count) return media.MERR_CORRUPT;
        frag.sample_count = count;
        frag.next_sample = 0;
        frag.dts = entry.dts;
        frag.next_fragment = n + 1;
        return media.MERR_OK;
    }
    return media.MERR_CORRUPT;
}

/// The track's next packet out of its fragments into `packet`.
pub fn read(file: *File, t: *Track, packet: *media.MediaPacket) i32 {
    const own = mp4.own(t);
    const frag = &own.frag;
    if (frag.next_sample >= frag.sample_count) {
        if (frag.next_fragment >= frag.count) return media.MERR_END;
        const loaded = load(file, t, frag.next_fragment);
        if (loaded != media.MERR_OK) return loaded;
    }
    const samples = frag.samples.?[0..frag.sample_count];
    const n = frag.next_sample;
    const sample = samples[n];
    // The packets right behind it in the file, read with it as the
    // buffer has room.
    var want: u64 = sample.size;
    var after = n + 1;
    while (after < samples.len and samples[after].offset == sample.offset + want and want + samples[after].size <= @max(_file.min_buffer, t.info.max_packet)) : (after += 1) {
        want += samples[after].size;
    }
    const result = packets.bytesAt(file, t, sample.offset, sample.size, want);
    if (result != media.MERR_OK) return result;

    const timescale = t.info.timescale;
    const dts: i64 = @intCast(frag.dts);
    const key = t.info.kind == media.MTRACK_AUDIO or sample.flags & non_sync == 0;
    const entry = frag.list.?[frag.next_fragment - 1];
    packet.* = .{
        .data = t.buffer.? + @as(usize, @intCast(sample.offset - t.cached_at)),
        .size = sample.size,
        .flags = if (key) media.MPKT_KEY else 0,
        .pts = _file.micros(dts + sample.shown - own.media_start, timescale) + own.empty_us,
        .dts = _file.micros(dts - own.media_start, timescale) + own.empty_us,
        .duration = @intCast(@min(_file.micros(sample.duration, timescale), ~@as(u32, 0))),
        .index = entry.first + n,
        .ticks = frag.dts,
    };
    frag.dts += sample.duration;
    frag.next_sample += 1;
    return media.MERR_OK;
}

/// The track's fragments put back to their start: the sample tables are
/// read before them.
pub fn rewind(t: *Track) void {
    const frag = &mp4.own(t).frag;
    frag.next_fragment = 0;
    frag.sample_count = 0;
    frag.next_sample = 0;
}

/// The last fragment of the track with a key packet at or before
/// `ticks`; null when none has.
pub fn keyFragment(t: *Track, ticks: u64) ?u32 {
    const frag = &mp4.own(t).frag;
    if (frag.count == 0) return null;
    const list = frag.list.?[0..frag.count];
    // The last fragment that begins at or before the time, then back to
    // one with a key packet at or before it.
    var low: usize = 0;
    var high: usize = list.len;
    while (low < high) {
        const middle = low + (high - low) / 2;
        if (list[middle].dts <= ticks) low = middle + 1 else high = middle;
    }
    var n = low;
    while (n > 0) {
        n -= 1;
        if (list[n].keyed and list[n].key_dts <= ticks) return @intCast(n);
    }
    return null;
}

/// The first fragment of the track with a key packet: where a track of
/// fragments alone starts when nothing is before the time.
pub fn firstKeyFragment(t: *Track) u32 {
    const frag = &mp4.own(t).frag;
    for (frag.list.?[0..frag.count], 0..) |entry, n| {
        if (entry.keyed) return @intCast(n);
    }
    return 0;
}

/// The track at the last key packet of fragment `n` at or before
/// `ticks` - its first key packet when none is: the fragment read, and
/// walked to it.
pub fn seekIn(file: *File, t: *Track, n: u32, ticks: u64) i32 {
    const frag = &mp4.own(t).frag;
    const loaded = load(file, t, n);
    if (loaded != media.MERR_OK) return loaded;
    const sound = t.info.kind == media.MTRACK_AUDIO;
    var dts = frag.dts;
    var chosen: u32 = 0;
    var chosen_dts = dts;
    var found = false;
    for (frag.samples.?[0..frag.sample_count], 0..) |sample, index| {
        if (found and dts > ticks) break;
        if (sound or sample.flags & non_sync == 0) {
            chosen = @intCast(index);
            chosen_dts = dts;
            found = true;
        }
        dts += sample.duration;
    }
    frag.next_sample = chosen;
    frag.dts = chosen_dts;
    return media.MERR_OK;
}
