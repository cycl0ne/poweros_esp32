// SPDX-License-Identifier: MIT
//! videoparse.library's host tests: the library made from its ROM tag on
//! the ROM's exec and utility, and an H.264 and an HEVC stream read
//! through it.
//!
//! `rows.h264`, the H.264 decoder's clip, is x264's (High, CABAC) of
//! ffmpeg's testsrc2 at 128x128, 24 frames: three slices a picture, B
//! pyramids, weighted P, four references, an IDR every 12. `rows.h265`,
//! the HEVC decoder's, is x265's (Main) of the same: 16x16 CTBs in three
//! slices a picture and wavefronts, B pyramids, weighted prediction, four
//! references, open GOPs (a CRA every 12 with RASL pictures before it).
//! Their events are read with the stream handed over whole, a unit a
//! packet and an access unit a packet, with the slots given back at once
//! and held back until the parser runs out of them, and with a seek on
//! the way: what they say is the same. `alt.ivf`, the VP9 decoder's
//! clip, is libvpx's (two passes, alternate references hidden in
//! superframes) of the same at 136x104, 24 frames shown; its frames are
//! read a packet at a time, the slots given back at once or held back.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const vp = sdk.videoparse;
const utility = sdk.utility;
const host = @import("host_rom");
const kexec = host.exec;
const videoparse_init = @import("../videoparse_init.zig");
const nal = @import("h264sets").nal;
const hevc_nal = @import("hevcsets").nal;
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;

const testing = std.testing;

test {
    _ = @import("../videoparse_lvo.zig");
    _ = @import("../parser/_parser.zig");
    _ = @import("../h264/dpb.zig");
    _ = @import("../h264/slice.zig");
    _ = @import("../h264/_h264.zig");
    _ = @import("../hevc/dpb.zig");
    _ = @import("../hevc/slice.zig");
    _ = @import("../hevc/_hevc.zig");
    _ = @import("../vp9/_vp9.zig");
    _ = @import("../av1/_av1.zig");
    _ = @import("writer.zig");
}

/// The decoders' clips.
const rows = @embedFile("../../codecs/h264/tests/rows.h264");
const rows_hevc = @embedFile("../../codecs/hevc/tests/rows.h265");
const alt_ivf = @embedFile("../../codecs/vp9/tests/alt.ivf");
const t1_ivf = @embedFile("../../codecs/av1/tests/t1.ivf");
const t5_ivf = @embedFile("../../codecs/av1/tests/t5.ivf");

/// Memory lent to exec: a parser takes some 265 KiB for H.264, 330 KiB
/// for HEVC.
var lent: [1024 * 1024]u8 align(16) = undefined;

/// exec and utility up with memory lent, the library made and opened.
const Rig = struct {
    ub: *host.utility.UtilityBase = undefined,
    region: *exec.MemHeader = undefined,
    library: *exec.Library = undefined,
    vpb: *VideoParseBase = undefined,

    fn up(rig: *Rig) !void {
        rig.ub = try host.utility.setUp();
        const sys = kexec.SysBase.iface();
        rig.region = sys.AddMemList(lent.len, exec.MEMF_ANY, 0, &lent, "lent").?;
        const lib = kexec.InitResident(kexec.SysBase, &videoparse_init.videoparse_library_tag, null) orelse return error.NoLibrary;
        rig.library = @ptrCast(@alignCast(lib));
        rig.vpb = @ptrCast(sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return error.NoBase);
    }

    /// The library closed and expunged, and nothing left behind.
    fn down(rig: *Rig) !void {
        const sys = kexec.SysBase.iface();
        sys.CloseLibrary(rig.vpb.lib());
        _ = sys.RemLibrary(rig.library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, vp.VIDEOPARSENAME) == null);
        try testing.expectEqual(@intFromPtr(rig.region.upper) - @intFromPtr(rig.region.lower), rig.region.free);
        sys.Remove(&rig.region.node);
        try host.utility.tearDown(rig.ub);
        kexec.deinit();
    }
};

/// How the stream is handed over and its slots given back.
const Way = struct {
    codec: u32 = vp.VPCODEC_H264,
    packets: enum { whole, units, access_units } = .whole,
    /// Slots given back only when the parser has none left (VPERR_FULL).
    hold: bool = false,
    /// The caller's own slots (VPA_Slots).
    slots: u32 = 0,
    /// After so many events: a seek to the stream's start.
    reset_after: ?u32 = null,
};

/// What the events said, by the pictures' own numbers counted from the
/// first (slots differ with the way they are given back): a hash, and
/// the counts.
const Trace = struct {
    hash: u64 = 0xcbf29ce484222325,
    sequences: u32 = 0,
    pictures: u32 = 0,
    slices: u32 = 0,
    decodes: u32 = 0,
    missing: u32 = 0,
    shown: u32 = 0,
    freed: u32 = 0,
    /// Pictures shown in an order count lower than the one before: once
    /// for each IDR picture after the first.
    turns: u32 = 0,
    last_poc: i32 = std.math.minInt(i32),
    /// Every shown picture's time came in the order the packets did.
    times_rise: bool = true,
    last_time: i64 = -1,
    first_uid: u32 = 0,
    uid_of: [64]u32 = @splat(0),
    poc_of: [64]i32 = @splat(0),

    /// The slots let go of together, in no order of their own (they go
    /// in slot order, and the slots differ with when they come back): by
    /// number, mixed in when another event comes.
    frees: u64 = 0,
    /// The sequence's slots, the caller's among them.
    slots: u32 = 0,
    /// HEVC's entry points: how many, and the bytes they span.
    entry_points: u32 = 0,
    entry_bytes: u64 = 0,

    fn mix(t: *Trace, v: anytype) void {
        const bits: u64 = @bitCast(@as(i64, v));
        t.hash = (t.hash ^ bits) *% 0x100000001b3;
    }

    fn mixFrees(t: *Trace) void {
        if (t.frees == 0) return;
        t.mix(vp.VPEV_FREE);
        t.mix(@as(i64, @bitCast(t.frees)));
        t.frees = 0;
    }

    /// A picture's number from the first one's.
    fn rel(t: *Trace, uid: u32) u32 {
        if (uid == 0) return 0;
        if (t.first_uid == 0) t.first_uid = uid;
        return uid -% t.first_uid +% 1;
    }

    /// An HEVC segment's entry points: given when it has any, and each
    /// substream they begin inside the data after the header.
    fn takePoints(t: *Trace, s: *const vp.VideoSlice, h: *const vp.hevc.HevcSliceHeader) !void {
        t.mix(h.num_entry_points);
        if (h.num_entry_points == 0) return testing.expect(h.entry_points == null);
        const points = h.entry_points.?[0..h.num_entry_points];
        var spanned: u64 = 0;
        for (points) |p| {
            try testing.expect(p > 0);
            spanned += p;
            t.mix(p);
        }
        // The unit as it came is at least its header longer than the data
        // without its escapes.
        try testing.expect(spanned < s.unit_bytes - s.data_bit / 8);
        t.entry_points += h.num_entry_points;
        t.entry_bytes += spanned;
    }

    fn take(t: *Trace, e: *const vp.VideoEvent) !void {
        if (e.kind != vp.VPEV_FREE) {
            t.mixFrees();
            t.mix(e.kind);
        }
        switch (e.kind) {
            vp.VPEV_SEQUENCE => {
                const s = e.sequence.?;
                t.sequences += 1;
                try testing.expectEqual(@as(u32, 128), s.width);
                try testing.expectEqual(@as(u32, 128), s.height);
                t.slots = s.slots;
                for ([_]u32{ s.coded_width, s.coded_height, s.dpb_frames, s.reorder, s.chroma_format, s.profile }) |v| t.mix(v);
            },
            vp.VPEV_PICTURE, vp.VPEV_MISSING => {
                const pic = e.picture.?;
                try testing.expectEqual(e.slot, pic.slot);
                if (e.kind == vp.VPEV_MISSING) t.missing += 1 else t.pictures += 1;
                t.uid_of[e.slot] = pic.uid;
                t.poc_of[e.slot] = @min(pic.poc[0], pic.poc[1]);
                for ([_]i64{ t.rel(pic.uid), pic.poc[0], pic.poc[1], pic.structure, @intFromBool(pic.idr), @intFromBool(pic.reference), pic.frame_num, pic.ref_count, pic.nal_type, @intFromBool(pic.irap), @intFromBool(pic.no_rasl_output), pic.st_rps_bits }) |v| t.mix(v);
                // The references in no order of their own: by number.
                var sum: u64 = 0;
                for (pic.refs[0..pic.ref_count]) |r| {
                    try testing.expectEqual(t.uid_of[r.slot], r.uid);
                    sum +%= @as(u64, t.rel(r.uid)) *% 0x9E3779B97F4A7C15 +% @as(u64, r.fields) +% @as(u64, @intFromBool(r.long_term)) * 7;
                }
                t.mix(@as(i64, @bitCast(sum)));
                // HEVC's sets, in their order.
                for (pic.rps, pic.rps_count) |set, count| {
                    t.mix(count);
                    for (set[0..count]) |idx| {
                        try testing.expect(idx < pic.ref_count);
                        t.mix(t.rel(pic.refs[idx].uid));
                    }
                }
            },
            vp.VPEV_SLICE => {
                const s = e.slice.?;
                t.slices += 1;
                for ([_]i64{ s.count[0], s.count[1], s.data_bit, s.rbsp_bytes, s.unit_bytes }) |v| t.mix(v);
                if (s.h264) |h| {
                    for ([_]i64{ @intFromEnum(h.kind), h.first_mb }) |v| t.mix(v);
                } else {
                    const h = s.hevc.?;
                    for ([_]i64{ @intFromEnum(h.slice_type), h.segment_address, @intFromBool(h.dependent) }) |v| t.mix(v);
                    try t.takePoints(s, h);
                    if (s.collocated != vp.VP_NO_SLOT) t.mix(t.rel(t.uid_of[s.collocated]));
                }
                for (0..2) |l| {
                    for (s.lists[l][0..s.count[l]]) |entry| {
                        if (entry.slot != vp.VP_NO_SLOT) try testing.expectEqual(t.uid_of[entry.slot], entry.uid);
                        for ([_]i64{ t.rel(entry.uid), entry.structure, @intFromBool(entry.long_term), entry.poc[0], entry.poc[1] }) |v| t.mix(v);
                    }
                }
            },
            vp.VPEV_DECODE => {
                t.decodes += 1;
                t.mix(t.rel(t.uid_of[e.slot]));
            },
            vp.VPEV_SHOW => {
                t.shown += 1;
                t.mix(t.rel(t.uid_of[e.slot]));
                const poc = t.poc_of[e.slot];
                if (poc <= t.last_poc) t.turns += 1;
                t.last_poc = poc;
                if (e.time <= t.last_time) t.times_rise = false;
                t.last_time = e.time;
            },
            vp.VPEV_FREE => {
                t.freed += 1;
                t.frees +%= @as(u64, t.rel(t.uid_of[e.slot])) *% 0x9E3779B97F4A7C15;
            },
            else => return error.UnknownEvent,
        }
    }
};

/// The caller's side of the slots: which it holds, and those the stream
/// let go of that it has not given back yet, oldest first.
const Slots = struct {
    held: [64]bool = @splat(false),
    waiting: [64]u8 = undefined,
    count: u32 = 0,

    fn give(s: *Slots, vpb: *VideoParseBase, parser: *vp.VideoParser, slot: u32) !void {
        try testing.expect(s.held[slot]);
        s.held[slot] = false;
        vpb.ReleaseVideoSlot(parser, slot);
    }

    fn oldest(s: *Slots, vpb: *VideoParseBase, parser: *vp.VideoParser) !void {
        if (s.count == 0) return error.Stuck;
        const slot = s.waiting[0];
        std.mem.copyForwards(u8, s.waiting[0 .. s.count - 1], s.waiting[1..s.count]);
        s.count -= 1;
        try s.give(vpb, parser, slot);
    }

    fn all(s: *Slots, vpb: *VideoParseBase, parser: *vp.VideoParser) !void {
        s.count = 0;
        for (&s.held, 0..) |held, slot| {
            if (held) try s.give(vpb, parser, @intCast(slot));
        }
    }
};

/// The packets of a stream in Annex B form: the whole of it, a unit each,
/// or an access unit each - which begins at an access unit delimiter, a
/// parameter set or SEI after a slice, or a slice that begins a picture
/// (first_mb_in_slice 0, first_slice_segment_in_pic_flag 1).
const Packets = struct {
    data: []const u8,
    way: @FieldType(Way, "packets"),
    hevc: bool = false,
    at: usize = 0,

    fn next(it: *Packets) ?[]const u8 {
        if (it.at >= it.data.len) return null;
        if (it.way == .whole) {
            it.at = it.data.len;
            return it.data;
        }
        var units = nal.AnnexB{ .data = it.data[it.at..] };
        const first = units.next() orelse {
            it.at = it.data.len;
            return null;
        };
        var end = it.data.len;
        if (it.way == .units) {
            if (units.next()) |u| end = startOf(it.data, u);
        } else {
            // Once a slice came, the next access unit begins.
            var sliced = it.isSlice(first);
            while (units.next()) |u| {
                if (sliced and it.begins(u)) {
                    end = startOf(it.data, u);
                    break;
                }
                if (it.isSlice(u)) sliced = true;
            }
        }
        const packet = it.data[it.at..end];
        it.at = end;
        return packet;
    }

    fn isSlice(it: *const Packets, u: []const u8) bool {
        if (it.hevc) {
            const h = hevc_nal.header(u) catch return false;
            return h.isSlice();
        }
        const kind = u[0] & 0x1F;
        return kind == 1 or kind == 5;
    }

    /// Whether the unit `u` begins an access unit, once a slice came.
    fn begins(it: *const Packets, u: []const u8) bool {
        if (it.hevc) {
            const h = hevc_nal.header(u) catch return false;
            if (h.isSlice()) return u.len > 2 and u[2] & 0x80 != 0;
            return (h.kind >= hevc_nal.Type.vps and h.kind <= hevc_nal.Type.aud) or h.kind == hevc_nal.Type.prefix_sei or
                (h.kind >= 41 and h.kind <= 44) or (h.kind >= 48 and h.kind <= 55);
        }
        const kind = u[0] & 0x1F;
        if (it.isSlice(u)) return u[1] & 0x80 != 0;
        return kind >= 6 and kind <= 9;
    }

    /// Where the start code before the unit `u` begins.
    fn startOf(data: []const u8, u: []const u8) usize {
        return @intFromPtr(u.ptr) - @intFromPtr(data.ptr) - 3;
    }
};

fn read(vpb: *VideoParseBase, way: Way) !Trace {
    var err: i32 = 0;
    const tags = [_]utility.TagItem{ .{ .tag = vp.VPA_Slots, .data = way.slots }, .{} };
    const parser = vpb.OpenVideoParser(way.codec, null, 0, &tags, &err) orelse return error.NoParser;
    const hevc = way.codec == vp.VPCODEC_HEVC;
    const stream = if (hevc) rows_hevc else rows;
    defer vpb.CloseVideoParser(parser);
    var trace: Trace = .{};
    var slots: Slots = .{};
    var packets: Packets = .{ .data = stream, .way = way.packets, .hevc = hevc };
    var events: u32 = 0;
    var index: i64 = 0;
    var ended = false;
    while (!ended) {
        var packet: vp.VideoPacket = .{ .time = index * 1000 };
        index += 1;
        if (packets.next()) |bytes| {
            packet.data = bytes.ptr;
            packet.bytes = @intCast(bytes.len);
            if (way.packets == .access_units) packet.flags = vp.VPPKT_ACCESS_UNIT;
        } else packet.flags = vp.VPPKT_END;
        try testing.expectEqual(vp.VPERR_OK, vpb.ParseVideoPacket(parser, &packet));
        var event: vp.VideoEvent = .{};
        while (true) {
            switch (vpb.NextVideoEvent(parser, &event)) {
                vp.VPERR_OK => {},
                vp.VPERR_NEED_DATA => break,
                vp.VPERR_END => {
                    ended = true;
                    break;
                },
                vp.VPERR_FULL => {
                    try slots.oldest(vpb, parser);
                    continue;
                },
                else => return error.Unexpected,
            }
            // The next packet is refused while this one has events.
            try testing.expectEqual(vp.VPERR_FULL, vpb.ParseVideoPacket(parser, &packet));
            try trace.take(&event);
            events += 1;
            switch (event.kind) {
                vp.VPEV_PICTURE => if (!event.picture.?.second_field) {
                    try testing.expect(!slots.held[event.slot]);
                    slots.held[event.slot] = true;
                },
                vp.VPEV_MISSING => slots.held[event.slot] = true,
                vp.VPEV_FREE => if (way.hold) {
                    slots.waiting[slots.count] = @intCast(event.slot);
                    slots.count += 1;
                } else try slots.give(vpb, parser, event.slot),
                else => {},
            }
            if (way.reset_after == events) {
                // A seek to the start: what the caller holds given back.
                vpb.ResetVideoParser(parser);
                try slots.all(vpb, parser);
                trace = .{};
                packets = .{ .data = stream, .way = way.packets, .hevc = hevc };
                index = 0;
                break;
            }
        }
    }
    trace.mixFrees();
    // Sixteen frames, the picture being decoded, a lone field (H.264's),
    // or sixteen pictures and two missing ones (HEVC's): the stream's own,
    // then the caller's.
    try testing.expectEqual(18 + way.slots, trace.slots);
    // Every slot handed out was let go of by the stream at its end.
    try slots.all(vpb, parser);
    try testing.expectEqual(trace.pictures + trace.missing, trace.freed);
    return trace;
}

test "rows.h264's events: its pictures, slices and references, shown in order, the same however it is handed over" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch |e| std.debug.panic("down: {}", .{e});

    const whole = try read(rig.vpb, .{});
    try testing.expectEqual(@as(u32, 1), whole.sequences);
    try testing.expectEqual(@as(u32, 24), whole.pictures);
    try testing.expectEqual(@as(u32, 72), whole.slices);
    try testing.expectEqual(@as(u32, 24), whole.decodes);
    try testing.expectEqual(@as(u32, 0), whole.missing);
    try testing.expectEqual(@as(u32, 24), whole.shown);
    try testing.expectEqual(@as(u32, 1), whole.turns);
    try sameEveryWay(rig.vpb, vp.VPCODEC_H264, whole);
}

test "rows.h265's events: its pictures, segments and reference picture sets, shown in order, the same however it is handed over" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch |e| std.debug.panic("down: {}", .{e});

    const whole = try read(rig.vpb, .{ .codec = vp.VPCODEC_HEVC });
    try testing.expectEqual(@as(u32, 1), whole.sequences);
    try testing.expectEqual(@as(u32, 24), whole.pictures);
    try testing.expectEqual(@as(u32, 24), whole.decodes);
    try testing.expectEqual(@as(u32, 0), whole.missing);
    try testing.expectEqual(@as(u32, 24), whole.shown);
    // One IDR picture at the start: the order counts rise throughout.
    try testing.expectEqual(@as(u32, 0), whole.turns);
    // Its rows of CTBs each a substream: the entry points to them as
    // ffmpeg's trace_headers reads them, 120 spanning 6354 bytes.
    try testing.expectEqual(@as(u32, 120), whole.entry_points);
    try testing.expectEqual(@as(u64, 6354), whole.entry_bytes);
    try sameEveryWay(rig.vpb, vp.VPCODEC_HEVC, whole);
}

/// The stream read a unit a packet and an access unit a packet says what
/// it says whole; with the slots held back, with the caller's own and
/// with seeks on the way, too.
/// An SEI message pair as a unit in Annex B form, with the NAL header
/// `head`: a mastering display of 1000 candelas, a brightest pixel of
/// 600. No two zero bytes in a row, so nothing is escaped.
fn lightUnit(comptime head: []const u8) []const u8 {
    const mastering = [_]u8{ 137, 24 } ++ [_]u8{0x11} ** 16 ++ [_]u8{ 0x00, 0x98, 0x96, 0x80, 1, 1, 1, 1 };
    const content = [_]u8{ 144, 4, 0x02, 0x58, 0x00, 0x32 };
    return &([_]u8{ 0, 0, 1 } ++ head[0..head.len].* ++ mastering ++ content ++ [_]u8{0x80});
}

/// `stream` read after `light`, a unit of its own: how many pictures
/// there were, and how many were said with the light it says.
fn lightOfPictures(vpb: *VideoParseBase, codec: u32, light: []const u8, stream: []const u8) ![2]u32 {
    var err: i32 = 0;
    const parser = vpb.OpenVideoParser(codec, null, 0, null, &err) orelse return error.NoParser;
    defer vpb.CloseVideoParser(parser);
    var slots: Slots = .{};
    var counts: [2]u32 = .{ 0, 0 };
    // The light (none where it is empty), the stream, then its end.
    for ([_]?[]const u8{ light, stream, null }) |part| {
        var packet: vp.VideoPacket = .{ .flags = vp.VPPKT_END };
        if (part) |bytes| {
            if (bytes.len == 0) continue;
            packet = .{ .data = bytes.ptr, .bytes = @intCast(bytes.len) };
        }
        try testing.expectEqual(vp.VPERR_OK, vpb.ParseVideoPacket(parser, &packet));
        var event: vp.VideoEvent = .{};
        while (true) {
            switch (vpb.NextVideoEvent(parser, &event)) {
                vp.VPERR_OK => {},
                vp.VPERR_NEED_DATA, vp.VPERR_END => break,
                else => return error.Unexpected,
            }
            switch (event.kind) {
                vp.VPEV_PICTURE => {
                    const pic = event.picture.?;
                    counts[0] += 1;
                    if (pic.peak_nits == 600) counts[1] += 1;
                    if (!pic.second_field) slots.held[event.slot] = true;
                },
                vp.VPEV_MISSING => slots.held[event.slot] = true,
                vp.VPEV_FREE => try slots.give(vpb, parser, event.slot),
                else => {},
            }
        }
    }
    try slots.all(vpb, parser);
    return counts;
}

test "the light a film was mastered for, from its SEI, said with every picture after it" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch |e| std.debug.panic("down: {}", .{e});

    // H.264's SEI unit, and HEVC's prefix SEI unit.
    try testing.expectEqual([2]u32{ 24, 24 }, try lightOfPictures(rig.vpb, vp.VPCODEC_H264, lightUnit(&.{0x06}), rows));
    try testing.expectEqual([2]u32{ 24, 24 }, try lightOfPictures(rig.vpb, vp.VPCODEC_HEVC, lightUnit(&.{ 0x4E, 0x01 }), rows_hevc));
    // A stream that says nothing of it.
    try testing.expectEqual([2]u32{ 24, 0 }, try lightOfPictures(rig.vpb, vp.VPCODEC_HEVC, &.{}, rows_hevc));
}

fn sameEveryWay(vpb: *VideoParseBase, codec: u32, whole: Trace) !void {
    var units = try read(vpb, .{ .codec = codec, .packets = .units });
    units.times_rise = whole.times_rise;
    units.last_time = whole.last_time;
    try testing.expectEqual(whole, units);
    const access_units = try read(vpb, .{ .codec = codec, .packets = .access_units });
    // An access unit a packet, each with its decoding time: the pictures
    // are shown at times that rise.
    try testing.expect(access_units.times_rise);
    try testing.expectEqual(whole.hash, access_units.hash);
    try testing.expectEqual(whole.shown, access_units.shown);
    for ([_]u32{ 0, 1, 4 }) |slots| {
        const held = try read(vpb, .{ .codec = codec, .hold = true, .slots = slots, .packets = .access_units });
        try testing.expectEqual(whole.hash, held.hash);
    }
    var at: u32 = 3;
    while (at < 200) : (at += 17) {
        const sought = try read(vpb, .{ .codec = codec, .reset_after = at, .packets = if (at & 1 != 0) .access_units else .units, .hold = at & 2 != 0 });
        try testing.expectEqual(whole.hash, sought.hash);
        try testing.expectEqual(whole.shown, sought.shown);
    }
}

/// What a VP9 stream's events said: their counts, and FNV-1a of the
/// pictures shown by their numbers counted from the first.
const Vp9Trace = struct {
    hash: u64 = 0xcbf29ce484222325,
    sequences: u32 = 0,
    pictures: u32 = 0,
    hidden: u32 = 0,
    shown: u32 = 0,
    freed: u32 = 0,
};

/// An IVF file's VP9 frames read a packet at a time: each slot given back
/// as soon as it is let go of, or held until the parser has none left;
/// a seek to the start after `reset_after` packets.
fn readIvf(vpb: *VideoParseBase, ivf: []const u8, hold: bool, reset_after: ?u32) !Vp9Trace {
    var err: i32 = 0;
    const parser = vpb.OpenVideoParser(vp.VPCODEC_VP9, null, 0, null, &err) orelse return error.NoParser;
    defer vpb.CloseVideoParser(parser);
    const start = std.mem.readInt(u16, ivf[6..8], .little);
    var t: Vp9Trace = .{};
    var slots: Slots = .{};
    // By slot: the picture's number, whether it is the stream's, and
    // whether its header said it is shown.
    var number: [64]u32 = @splat(0);
    var live: [64]bool = @splat(false);
    var first_uid: u32 = 0;
    var at: usize = start;
    var count: u32 = 0;
    while (true) {
        count += 1;
        if (reset_after == count) {
            vpb.ResetVideoParser(parser);
            try slots.all(vpb, parser);
            live = @splat(false);
            t = .{};
            first_uid = 0;
            at = start;
        }
        var packet: vp.VideoPacket = .{ .time = count };
        if (at + 12 <= ivf.len) {
            const size = std.mem.readInt(u32, ivf[at..][0..4], .little);
            packet.data = ivf[at + 12 ..].ptr;
            packet.bytes = size;
            at += 12 + size;
        } else packet.flags = vp.VPPKT_END;
        try testing.expectEqual(vp.VPERR_OK, vpb.ParseVideoPacket(parser, &packet));
        var event: vp.VideoEvent = .{};
        while (true) {
            const got = vpb.NextVideoEvent(parser, &event);
            if (got == vp.VPERR_NEED_DATA) break;
            if (got == vp.VPERR_END) {
                for (live) |l| try testing.expect(!l);
                try slots.all(vpb, parser);
                return t;
            }
            if (got == vp.VPERR_FULL) {
                try slots.oldest(vpb, parser);
                continue;
            }
            try testing.expectEqual(vp.VPERR_OK, got);
            switch (event.kind) {
                vp.VPEV_SEQUENCE => {
                    const q = event.sequence.?;
                    try testing.expectEqual(vp.VPCODEC_VP9, q.codec);
                    try testing.expectEqual(@as(u32, 136), q.width);
                    try testing.expectEqual(@as(u32, 104), q.height);
                    try testing.expectEqual(@as(u32, 9), q.slots);
                    t.sequences += 1;
                },
                vp.VPEV_PICTURE => {
                    const pic = event.picture.?;
                    const h = pic.vp9.?;
                    try testing.expect(!live[pic.slot]);
                    // Its references are the stream's pictures.
                    for (pic.refs[0..pic.ref_count]) |r| {
                        if (r.slot != vp.VP_NO_SLOT) try testing.expect(live[r.slot]);
                    }
                    if (t.pictures == 0) first_uid = pic.uid;
                    number[pic.slot] = pic.uid - first_uid;
                    live[pic.slot] = true;
                    slots.held[pic.slot] = true;
                    try testing.expect(h.width == 136 and h.height == 104);
                    t.pictures += 1;
                    if (!h.show_frame) t.hidden += 1;
                },
                vp.VPEV_SLICE => {
                    const sl = event.slice.?;
                    try testing.expect(sl.data_bit != 0 and sl.data_bit < sl.unit_bytes * 8);
                },
                vp.VPEV_DECODE => {},
                vp.VPEV_SHOW => {
                    try testing.expect(live[event.slot]);
                    t.hash = (t.hash ^ number[event.slot]) *% 0x100000001b3;
                    t.shown += 1;
                },
                vp.VPEV_FREE => {
                    try testing.expect(live[event.slot]);
                    live[event.slot] = false;
                    t.freed += 1;
                    if (hold) {
                        slots.waiting[slots.count] = @intCast(event.slot);
                        slots.count += 1;
                    } else try slots.give(vpb, parser, event.slot);
                },
                else => return error.Unexpected,
            }
        }
    }
}

test "alt.ivf's events: its frames, the hidden ones among them, shown as they say, the same with the slots held back and after a seek" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch |e| std.debug.panic("down: {}", .{e});

    const once = try readIvf(rig.vpb, alt_ivf, false, null);
    try testing.expectEqual(@as(u32, 1), once.sequences);
    try testing.expectEqual(@as(u32, 24), once.shown);
    try testing.expect(once.hidden != 0);
    try testing.expectEqual(once.pictures, once.freed);
    try testing.expectEqual(once, try readIvf(rig.vpb, alt_ivf, true, null));
    for ([_]u32{ 2, 7, 13 }) |at| {
        try testing.expectEqual(once, try readIvf(rig.vpb, alt_ivf, at & 1 != 0, at));
    }
}

/// What an AV1 stream's events said: their counts, how many frames were
/// shown with film grain, and FNV-1a of the pictures shown by their
/// numbers counted from the first.
const Av1Trace = struct {
    hash: u64 = 0xcbf29ce484222325,
    sequences: u32 = 0,
    pictures: u32 = 0,
    hidden: u32 = 0,
    slices: u32 = 0,
    shown: u32 = 0,
    grained: u32 = 0,
    freed: u32 = 0,
};

const Av1Way = struct {
    /// Each packet marked as its temporal unit: its frame shown at its
    /// end, else at the next temporal delimiter.
    access_units: bool = true,
    /// Slots given back only when the parser has none left (VPERR_FULL).
    hold: bool = false,
    /// After so many packets: a seek to the stream's start.
    reset_after: ?u32 = null,
};

/// An IVF file's AV1 temporal units read a packet at a time, its frames
/// `width` by `height` and `tiles` tiles each.
fn readAv1(vpb: *VideoParseBase, ivf: []const u8, width: u32, height: u32, tiles: u32, way: Av1Way) !Av1Trace {
    var err: i32 = 0;
    const parser = vpb.OpenVideoParser(vp.VPCODEC_AV1, null, 0, null, &err) orelse return error.NoParser;
    defer vpb.CloseVideoParser(parser);
    const start = std.mem.readInt(u16, ivf[6..8], .little);
    var t: Av1Trace = .{};
    var slots: Slots = .{};
    var number: [64]u32 = @splat(0);
    var live: [64]bool = @splat(false);
    var first_uid: u32 = 0;
    var tile_next: u32 = 0;
    var in_frame = false;
    var at: usize = start;
    var count: u32 = 0;
    while (true) {
        count += 1;
        if (way.reset_after == count) {
            vpb.ResetVideoParser(parser);
            try slots.all(vpb, parser);
            live = @splat(false);
            t = .{};
            first_uid = 0;
            in_frame = false;
            at = start;
        }
        var packet: vp.VideoPacket = .{ .time = count };
        if (at + 12 <= ivf.len) {
            const size = std.mem.readInt(u32, ivf[at..][0..4], .little);
            packet.data = ivf[at + 12 ..].ptr;
            packet.bytes = size;
            if (way.access_units) packet.flags = vp.VPPKT_ACCESS_UNIT;
            at += 12 + size;
        } else packet.flags = vp.VPPKT_END;
        try testing.expectEqual(vp.VPERR_OK, vpb.ParseVideoPacket(parser, &packet));
        var event: vp.VideoEvent = .{};
        while (true) {
            const got = vpb.NextVideoEvent(parser, &event);
            if (got == vp.VPERR_NEED_DATA) break;
            if (got == vp.VPERR_END) {
                for (live) |l| try testing.expect(!l);
                try slots.all(vpb, parser);
                return t;
            }
            if (got == vp.VPERR_FULL) {
                try slots.oldest(vpb, parser);
                continue;
            }
            try testing.expectEqual(vp.VPERR_OK, got);
            switch (event.kind) {
                vp.VPEV_SEQUENCE => {
                    const q = event.sequence.?;
                    try testing.expectEqual(vp.VPCODEC_AV1, q.codec);
                    try testing.expectEqual(width, q.width);
                    try testing.expectEqual(height, q.height);
                    try testing.expectEqual(@as(u32, 10), q.slots);
                    try testing.expect(q.av1 != null);
                    t.sequences += 1;
                },
                vp.VPEV_PICTURE => {
                    const pic = event.picture.?;
                    const h = pic.av1.?;
                    try testing.expect(pic.av1_sequence != null);
                    try testing.expect(!live[pic.slot] and !in_frame);
                    // Its references are the stream's pictures.
                    for (pic.refs[0..pic.ref_count]) |r| {
                        if (r.slot != vp.VP_NO_SLOT) try testing.expect(live[r.slot]);
                    }
                    if (t.pictures == 0) first_uid = pic.uid;
                    number[pic.slot] = pic.uid - first_uid;
                    live[pic.slot] = true;
                    slots.held[pic.slot] = true;
                    try testing.expect(h.upscaled_width == width and h.frame_height == height);
                    try testing.expectEqual(tiles, h.tile_cols * h.tile_rows);
                    t.pictures += 1;
                    if (!h.show_frame) t.hidden += 1;
                    in_frame = true;
                    tile_next = 0;
                },
                vp.VPEV_SLICE => {
                    const sl = event.slice.?;
                    try testing.expect(in_frame and sl.unit_bytes != 0);
                    try testing.expectEqual(tile_next, sl.tile);
                    tile_next += 1;
                    t.slices += 1;
                },
                vp.VPEV_DECODE => {
                    try testing.expectEqual(tiles, tile_next);
                    in_frame = false;
                },
                vp.VPEV_SHOW => {
                    try testing.expect(live[event.slot] and !in_frame);
                    const h = event.picture.?.av1.?;
                    if (h.film_grain.apply_grain) t.grained += 1;
                    t.hash = (t.hash ^ number[event.slot]) *% 0x100000001b3;
                    t.shown += 1;
                },
                vp.VPEV_FREE => {
                    try testing.expect(live[event.slot]);
                    live[event.slot] = false;
                    t.freed += 1;
                    if (way.hold) {
                        slots.waiting[slots.count] = @intCast(event.slot);
                        slots.count += 1;
                    } else try slots.give(vpb, parser, event.slot);
                },
                else => return error.Unexpected,
            }
        }
    }
}

test "t1.ivf's and t5.ivf's events: frames, hidden ones among them, each tile a slice, shown at their temporal unit's end, the same with the slots held back, without units marked and after a seek" {
    var rig: Rig = .{};
    try rig.up();
    defer rig.down() catch |e| std.debug.panic("down: {}", .{e});

    const once = try readAv1(rig.vpb, t1_ivf, 200, 112, 4, .{});
    try testing.expectEqual(@as(u32, 1), once.sequences);
    try testing.expectEqual(@as(u32, 24), once.shown);
    try testing.expect(once.hidden != 0);
    try testing.expectEqual(4 * once.pictures, once.slices);
    try testing.expectEqual(once.pictures, once.freed);
    try testing.expectEqual(once, try readAv1(rig.vpb, t1_ivf, 200, 112, 4, .{ .hold = true }));
    try testing.expectEqual(once, try readAv1(rig.vpb, t1_ivf, 200, 112, 4, .{ .access_units = false }));
    for ([_]u32{ 2, 7, 13 }) |at| {
        try testing.expectEqual(once, try readAv1(rig.vpb, t1_ivf, 200, 112, 4, .{ .hold = at & 1 != 0, .reset_after = at }));
    }
    // Every frame shown with the film grain it says.
    const grain = try readAv1(rig.vpb, t5_ivf, 96, 56, 1, .{});
    try testing.expectEqual(@as(u32, 8), grain.shown);
    try testing.expectEqual(@as(u32, 8), grain.grained);
}
