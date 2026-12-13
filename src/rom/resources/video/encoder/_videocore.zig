// SPDX-License-Identifier: MPL-2.0
//! The VideoCore firmware's H.264 encoder as the resource's encoder
//! backend - the Raspberry Pi 4B's and the Compute Module 4's: what the
//! encoding calls hand an encoder to on the BCM2711, mapped onto the
//! firmware's session in `_mmal.zig`, which keeps a shape of its own.
//!
//! **Where**: a board whose system tags list the firmware's queue
//! (PARTKIND_FIRMWARE, CHIP_BCM2711_VCHIQ) has it; `find` asks
//! expansion.library once, at the resource's init. A BCM2712 board - the
//! Pi 5, the Compute Module 5 - lists no such queue: its chip has no
//! encoder, so VideoEncCodecs answers 0 there and every open is refused.
//!
//! **What it takes**: H.264 from 32 x 32 to 1920 x 1920, coded in whole
//! macroblocks, from NV12 or I420 - the firmware's list has one of the
//! two, and the session rearranges the other as it copies. RGB is not
//! offered: whether the firmware takes it is known only once a
//! component asks it. The parameters map one to one: a fixed QP (22 and
//! 24 where none is given), a bit rate held on average or picture by
//! picture (25 kbit/s to 25 Mbit/s), the pictures from one key picture
//! to the next, profile and level (High and the lowest level that holds
//! the stream where none is asked), the preset. It codes Main and High,
//! always with CABAC, at every preset; a Baseline stream is refused, as
//! a profile it does not code is, and is left to software.
//!
//! **The headers are the firmware's**: GetVideoEncoderInfo says
//! VEINFO_OWN_HEADERS, and a picture's slice header and units are not
//! read. The firmware writes the parameter sets as a packet of their
//! own, before each key picture. They are held here and put in front of
//! the key picture's units in its packet, so that every packet is one
//! picture's - numbered in the order the pictures were fed - and holds
//! what a decoder starts from, the same form a chip whose headers the
//! caller writes hands out. Such a packet is copied into a block of its
//! own here (`joined`), lent until it is released; any other packet is
//! the session's own, lent as it is.
//!
//! **The end**: FlushVideoEncoder hands the firmware the end of the
//! stream; ReceiveVideoPacket then waits for each packet still to come.
//! A picture fed after that starts the stream again - a key picture, its
//! parameter sets in front.

const sdk = @import("sdk");
const exec = sdk.exec;
const types = sdk.resources.video;
const st = sdk.expansion.systemtags;
const ExecBase = sdk.interface.exec.ExecBase;
const ExpansionBase = sdk.interface.expansion.ExpansionBase;
const VideoBase = @import("../video_base.zig").VideoBase;
const encoding = @import("_encoder.zig");
const firmware = @import("_mmal.zig");

/// What the firmware's encoder takes: H.264 from 32 x 32 to 1920 x 1920,
/// coded in whole macroblocks, from NV12 or I420.
const h264_limits: types.VideoEncLimits = .{
    .least_width = firmware.least_side,
    .least_height = firmware.least_side,
    .most_width = firmware.most_side,
    .most_height = firmware.most_side,
    .align_width = 16,
    .align_height = 16,
    .formats = 1 << types.VEFMT_NV12 | 1 << types.VEFMT_I420,
};

/// The quantisers of key and other pictures where none is asked for.
const default_qp_i: u8 = 22;
const default_qp_p: u8 = 24;

/// What a joined packet's `private` says: none of the session's slots,
/// which count from 1 to a few.
const joined_mark: u32 = 0x100;

/// Whether the board lists the firmware's queue, through which its H.264
/// encoder is reached.
///
/// INPUTS:
/// - `sys` - exec.
///
/// RESULT:
/// True where the system tags have a PARTKIND_FIRMWARE part of
/// CHIP_BCM2711_VCHIQ; false otherwise, and without expansion.library.
///
/// CONTEXT:
/// - Waits: no. - Interrupts: no. - Locks: none.
/// - Process: a Task will do; the resource's init asks it.
pub fn find(sys: *ExecBase) bool {
    const expansion_lib = sys.OpenLibrary(sdk.expansion.EXPANSIONNAME, 1) orelse return false;
    defer sys.CloseLibrary(expansion_lib);
    const eb: *ExpansionBase = @ptrCast(expansion_lib);
    return eb.FindBoardPart(null, st.PARTKIND_FIRMWARE, st.CHIP_BCM2711_VCHIQ) != null;
}

/// An encoder on the firmware: the session, and what is held here for
/// the packets.
pub const VideoCore = struct {
    vb: *VideoBase,
    session: *firmware.Session,
    encoder_info: types.VideoEncInfo,
    /// The parameter sets the firmware wrote last, held for the key
    /// picture they go in front of: `sets_bytes` of `sets_room`.
    sets: ?[*]u8 = null,
    sets_room: u32 = 0,
    sets_bytes: u32 = 0,
    /// A key picture's packet with its parameter sets in front, while it
    /// is lent.
    joined: ?[*]u8 = null,
    joined_room: u32 = 0,
    joined_lent: bool = false,
    /// The pictures whose packets were handed out.
    handed: u32 = 0,

    // --- the backend's functions ---------------------------------------------

    pub fn codecs(vb: *VideoBase, codec: u32, limits: ?*types.VideoEncLimits) u32 {
        if (!vb.firmware_encoder) return 0;
        if (codec == types.VDCODEC_H264) {
            if (limits) |into| into.* = h264_limits;
        }
        return types.VDCODEC_H264;
    }

    pub fn open(vb: *VideoBase, params: *const types.VideoEncParams) encoding.Error!*VideoCore {
        const sys = vb.sys_base;
        const wanted = paramsOf(params) orelse return error.Unsupported;
        const memory = sys.AllocMem(@sizeOf(VideoCore), exec.MEMF_CLEAR | exec.MEMF_SYSTEM) orelse return error.NoMemory;
        const session = firmware.open(vb, &wanted) catch |why| {
            sys.FreeMem(memory, @sizeOf(VideoCore));
            return switch (why) {
                error.Unsupported => error.Unsupported,
                error.NoMemory => error.NoMemory,
                error.NoEngine, error.Full, error.Failed => error.NoEngine,
            };
        };
        var said: firmware.Info = .{};
        firmware.info(session, &said);
        const encoder: *VideoCore = @ptrCast(@alignCast(memory));
        encoder.* = .{ .vb = vb, .session = session, .encoder_info = infoOf(&said, &wanted) };
        return encoder;
    }

    pub fn info(encoder: *VideoCore, into: *types.VideoEncInfo) u32 {
        into.* = encoder.encoder_info;
        return types.VDERR_OK;
    }

    pub fn feed(encoder: *VideoCore, picture: *const types.VideoEncPicture) u32 {
        const given: firmware.Picture = .{
            .planes = picture.planes,
            .pitches = picture.pitches,
            .time = picture.time,
            .kind = switch (picture.kind) {
                types.VEPIC_KEY => .key,
                types.VEPIC_NOT_KEY => .not_key,
                else => .auto,
            },
        };
        firmware.feed(encoder.session, &given) catch |why| return codeOf(why);
        return types.VDERR_OK;
    }

    pub fn receive(encoder: *VideoCore, packet: *types.VideoEncPacket) u32 {
        while (true) {
            // Parameter sets held go in front of the next picture, in the
            // block a joined packet is lent in.
            if (encoder.sets_bytes != 0 and encoder.joined_lent) return types.VDERR_FULL;
            var got: firmware.Packet = .{};
            const ready = firmware.receive(encoder.session, &got) catch |why| return codeOf(why);
            if (!ready) return types.VDERR_NEED_DATA;
            if (got.config) {
                const kept = encoder.keepSets(got.data.?[0..got.bytes]);
                firmware.release(encoder.session, &got);
                if (!kept) return types.VDERR_NO_MEMORY;
                continue;
            }
            if (encoder.sets_bytes == 0) {
                packet.* = .{
                    .data = got.data,
                    .length = got.bytes,
                    .coded = got.bytes,
                    .flags = if (got.key) types.VEPKT_KEY else 0,
                    .time = got.time,
                    .number = encoder.handed,
                    .private = got.slot,
                };
            } else {
                const length = encoder.sets_bytes + got.bytes;
                if (!encoder.joinedRoom(length)) {
                    firmware.release(encoder.session, &got);
                    return types.VDERR_NO_MEMORY;
                }
                const into = encoder.joined.?;
                @memcpy(into[0..encoder.sets_bytes], encoder.sets.?[0..encoder.sets_bytes]);
                @memcpy(into[encoder.sets_bytes..length], got.data.?[0..got.bytes]);
                packet.* = .{
                    .data = into,
                    .length = length,
                    .coded = got.bytes,
                    .flags = if (got.key) types.VEPKT_KEY else 0,
                    .time = got.time,
                    .number = encoder.handed,
                    .private = joined_mark,
                };
                firmware.release(encoder.session, &got);
                encoder.sets_bytes = 0;
                encoder.joined_lent = true;
            }
            encoder.handed +%= 1;
            return types.VDERR_OK;
        }
    }

    pub fn release(encoder: *VideoCore, packet: *types.VideoEncPacket) void {
        const lent = packet.private;
        if (lent == 0) return;
        if (lent == joined_mark) {
            if (packet.data != encoder.joined) return;
            encoder.joined_lent = false;
        } else {
            var back: firmware.Packet = .{ .slot = lent };
            firmware.release(encoder.session, &back);
        }
        packet.data = null;
        packet.private = 0;
    }

    pub fn flush(encoder: *VideoCore) void {
        // A failure is the session's from here on, and the next call
        // answers it.
        firmware.flush(encoder.session) catch {};
    }

    pub fn close(encoder: *VideoCore) void {
        const sys = encoder.vb.sys_base;
        firmware.close(encoder.session);
        if (encoder.sets) |sets| sys.FreeMem(sets, encoder.sets_room);
        if (encoder.joined) |joined| sys.FreeMem(joined, encoder.joined_room);
        sys.FreeMem(encoder, @sizeOf(VideoCore));
    }

    // --- the packets -----------------------------------------------------------

    /// The parameter sets the firmware wrote, held in place of any held
    /// before: false without the memory.
    fn keepSets(encoder: *VideoCore, bytes: []const u8) bool {
        const length: u32 = @intCast(bytes.len);
        if (length > encoder.sets_room) {
            const sys = encoder.vb.sys_base;
            if (encoder.sets) |sets| sys.FreeMem(sets, encoder.sets_room);
            encoder.sets = null;
            encoder.sets_room = 0;
            encoder.sets_bytes = 0;
            const room = @max(length, 256);
            encoder.sets = @ptrCast(sys.AllocMem(room, exec.MEMF_ANY | exec.MEMF_SYSTEM) orelse return false);
            encoder.sets_room = room;
        }
        @memcpy(encoder.sets.?[0..length], bytes);
        encoder.sets_bytes = length;
        return true;
    }

    /// The joined packet's block made to hold `length` bytes: false
    /// without the memory.
    fn joinedRoom(encoder: *VideoCore, length: u32) bool {
        if (length <= encoder.joined_room) return true;
        const sys = encoder.vb.sys_base;
        if (encoder.joined) |joined| sys.FreeMem(joined, encoder.joined_room);
        encoder.joined = null;
        encoder.joined_room = 0;
        const room = (length + 4095) & ~@as(u32, 4095);
        encoder.joined = @ptrCast(sys.AllocMem(room, exec.MEMF_ANY | exec.MEMF_SYSTEM) orelse return false);
        encoder.joined_room = room;
        return true;
    }
};

/// The session's parameters for the resource's: null for a codec, a
/// format or a way of spending bits the firmware's encoder has not.
fn paramsOf(params: *const types.VideoEncParams) ?firmware.Params {
    if (params.codec != types.VDCODEC_H264) return null;
    var wanted: firmware.Params = .{
        .width = params.width,
        .height = params.height,
        .rate_num = params.rate_num,
        .rate_den = params.rate_den,
        .format = switch (params.format) {
            types.VEFMT_NV12 => .nv12,
            types.VEFMT_I420 => .i420,
            else => return null,
        },
        .bit_rate = params.bit_rate,
        .buffer_bits = params.buffer_bits,
        .gop = encoding.gopOf(params),
        .profile = params.profile,
        .level = params.level,
        .preset = params.preset,
    };
    switch (params.rate_control) {
        types.VERC_CQP => {
            if (params.qp_i > 51 or params.qp_p > 51) return null;
            wanted.rate_control = .constant_qp;
            wanted.qp_i = if (params.qp_i != 0) @intCast(params.qp_i) else default_qp_i;
            wanted.qp_p = if (params.qp_p != 0) @intCast(params.qp_p) else default_qp_p;
        },
        types.VERC_ABR => wanted.rate_control = .average,
        types.VERC_CBR => wanted.rate_control = .constant,
        else => return null,
    }
    return wanted;
}

/// What GetVideoEncoderInfo says of a session the firmware began as
/// `said`, for `wanted`: its own headers, CABAC, one reference picture;
/// the fields of a header the caller would write are 0.
fn infoOf(said: *const firmware.Info, wanted: *const firmware.Params) types.VideoEncInfo {
    return .{
        .profile = said.profile,
        .level = said.level,
        .coded_width = said.coded_width,
        .coded_height = said.coded_height,
        .references = 1,
        .gop = wanted.gop,
        .largest_packet = said.largest_packet,
        .flags = types.VEINFO_OWN_HEADERS | types.VEINFO_CABAC,
    };
}

/// A session's error as the calls answer it.
fn codeOf(why: firmware.Error) u32 {
    return switch (why) {
        error.Full => types.VDERR_FULL,
        error.Unsupported => types.VDERR_UNSUPPORTED,
        error.NoMemory => types.VDERR_NO_MEMORY,
        error.NoEngine => types.VDERR_NO_ENGINE,
        error.Failed => types.VDERR_CORRUPT,
    };
}

// --- tests (host: ./zig build test) -----------------------------------------
//
// The firmware is `_mmal.zig`'s fake, behind a vchiq.resource of the
// tests' own; the board's system tags a list of the tests' own, read by
// expansion.library as it reads a board's.

const std = @import("std");
const testing = std.testing;
const kexec = @import("../../../libs/exec/exec.zig");
const kutility = @import("../../../libs/utility/utility.zig");
const kexpansion = @import("../../../libs/expansion/expansion.zig");
const utility = sdk.utility;
const mmal = sdk.hardware.mmal;
const video_init = @import("../video_init.zig");
const opening = @import("openvideoencoder.zig");

test "the encoder the chip has: the firmware's on the BCM2711, the AMD device's on x86-64, none elsewhere" {
    try testing.expect(encoding.BackendOf(.bcm2711) == VideoCore);
    try testing.expect(encoding.BackendOf(.vcn) == @import("_vcn.zig").Vcn);
    try testing.expect(encoding.BackendOf(.none) == encoding.None);
    try testing.expect(encoding.BackendOf(.wave511) == encoding.None);
    try testing.expectEqual(video_init.Engine.bcm2711, video_init.engineOf(.a64v80));
    try testing.expectEqual(video_init.Engine.vcn, video_init.engineOf(.x64uefi));
    try testing.expectEqual(video_init.Engine.none, video_init.engineOf(.esp32s3));
}

/// A board's system tags with the firmware's queue among its parts, or
/// without it, and the ROM tag that carries them.
const Board = struct {
    queue: [3]utility.TagItem = .{
        .{ .tag = st.PART_Kind, .data = st.PARTKIND_FIRMWARE },
        .{ .tag = st.PART_Chip, .data = st.CHIP_BCM2711_VCHIQ },
        .{ .tag = utility.TAG_DONE, .data = 0 },
    },
    mailbox: [3]utility.TagItem = .{
        .{ .tag = st.PART_Kind, .data = st.PARTKIND_FIRMWARE },
        .{ .tag = st.PART_Chip, .data = st.CHIP_RPI_FIRMWARE },
        .{ .tag = utility.TAG_DONE, .data = 0 },
    },
    root: [4]utility.TagItem = undefined,
    resident: exec.Resident = undefined,
    table: [2]?*const exec.Resident = undefined,

    fn build(board: *Board, with_queue: bool) void {
        board.root = .{
            .{ .tag = st.SYSTAG_Name, .data = @intFromPtr("Test board") },
            .{ .tag = st.SYSTAG_Part, .data = @intFromPtr(&board.mailbox) },
            if (with_queue) .{ .tag = st.SYSTAG_Part, .data = @intFromPtr(&board.queue) } else .{ .tag = utility.TAG_DONE, .data = 0 },
            .{ .tag = utility.TAG_DONE, .data = 0 },
        };
        board.resident = .{
            .match_tag = &board.resident,
            .type = .board,
            .name = sdk.expansion.SYSTEM_RESIDENT,
            .init = &board.root,
        };
        board.table = .{ &board.resident, null };
    }
};

/// Whether `find` sees the queue on `board`: exec, utility.library and
/// expansion.library started on it, and taken down again.
fn findOn(board: *Board) !bool {
    const ub = try kutility.setUp();
    defer kexec.deinit();
    kexec.SysBase.res_modules = &board.table;
    const made = kexec.InitResident(kexec.SysBase, &kexpansion.expansion_library_tag, null) orelse return error.NoExpansion;
    const eb: *kexpansion.ExpansionBase = @fieldParentPtr("lib", @as(*exec.Library, @ptrCast(@alignCast(made))));
    const found = find(kexec.SysBase.iface());
    kexpansion.testTakeDown(eb);
    try kutility.tearDown(ub);
    return found;
}

test "the firmware's encoder where the board lists the firmware's queue, none where it does not" {
    var board: Board = .{};
    board.build(true);
    try testing.expect(try findOn(&board));
    // A Pi 5's: the firmware, and no queue to an encoder.
    board.build(false);
    try testing.expect(!try findOn(&board));
}

/// The fake's picture as the resource's calls take it: NV12, its rows
/// 48 bytes apart.
fn pictureOf(source: *const firmware.Source, time: u64, kind: u32) types.VideoEncPicture {
    return .{ .planes = .{ &source.luma, &source.chroma, null }, .pitches = .{ 48, 48, 0 }, .time = time, .kind = kind };
}

const small: types.VideoEncParams = .{ .width = 40, .height = 36, .rate_num = 25, .rate_den = 1, .rate_control = types.VERC_ABR, .bit_rate = 2_000_000, .gop = 30, .preset = types.VEPRESET_BALANCE };

test "an encoder on the firmware through the resource's calls: limits, its own headers, the parameter sets in front of each key picture, the end, and on again" {
    var fw: firmware.Firmware = undefined;
    var rig = try firmware.Rig.up(&fw, true);
    defer kexec.deinit();
    const vb = rig.vb;

    // Without the queue on the board: no codecs, the open refused before
    // the firmware is asked.
    var limits: types.VideoEncLimits = .{};
    try testing.expectEqual(@as(u32, 0), VideoCore.codecs(vb, types.VDCODEC_H264, &limits));
    var err: u32 = 99;
    try testing.expectEqual(@as(?*types.VideoEncoder, null), opening.openWith(VideoCore, vb, &small, &err));
    try testing.expectEqual(types.VDERR_UNSUPPORTED, err);
    try testing.expectEqual(@as(u32, 0), fw.create_length);

    vb.firmware_encoder = true;
    try testing.expectEqual(types.VDCODEC_H264, VideoCore.codecs(vb, types.VDCODEC_H264, &limits));
    try testing.expectEqual(@as(u32, 32), limits.least_width);
    try testing.expectEqual(@as(u32, 1920), limits.most_height);
    try testing.expectEqual(@as(u32, 16), limits.align_width);
    try testing.expectEqual(@as(u32, 1 << types.VEFMT_NV12 | 1 << types.VEFMT_I420), limits.formats);
    // Outside them: too wide, RGB, another codec; a rate the firmware
    // does not hold is the session's to refuse.
    var refused = small;
    refused.width = 1922;
    try testing.expectEqual(@as(?*types.VideoEncoder, null), opening.openWith(VideoCore, vb, &refused, &err));
    try testing.expectEqual(types.VDERR_UNSUPPORTED, err);
    refused = small;
    refused.format = types.VEFMT_BGRA32;
    try testing.expectEqual(@as(?*types.VideoEncoder, null), opening.openWith(VideoCore, vb, &refused, &err));
    refused = small;
    refused.codec = types.VDCODEC_H265;
    try testing.expectEqual(@as(?*types.VideoEncoder, null), opening.openWith(VideoCore, vb, &refused, &err));
    refused = small;
    refused.bit_rate = 20_000;
    try testing.expectEqual(@as(?*types.VideoEncoder, null), opening.openWith(VideoCore, vb, &refused, &err));
    try testing.expectEqual(types.VDERR_UNSUPPORTED, err);
    // Baseline is not coded here: refused before the firmware is asked.
    refused = small;
    refused.profile = 66;
    try testing.expectEqual(@as(?*types.VideoEncoder, null), opening.openWith(VideoCore, vb, &refused, &err));
    try testing.expectEqual(types.VDERR_UNSUPPORTED, err);
    try testing.expectEqual(@as(u32, 0), fw.create_length);

    const handle = opening.openWith(VideoCore, vb, &small, &err) orelse return error.NotOpened;
    try testing.expectEqual(types.VDERR_OK, err);
    const encoder: *VideoCore = @ptrCast(@alignCast(handle));
    var said: types.VideoEncInfo = .{};
    try testing.expectEqual(types.VDERR_OK, VideoCore.info(encoder, &said));
    try testing.expectEqual(@as(u32, 100), said.profile);
    try testing.expectEqual(@as(u32, 20), said.level);
    try testing.expectEqual(@as(u32, 48), said.coded_width);
    try testing.expectEqual(@as(u32, 48), said.coded_height);
    try testing.expectEqual(@as(u32, 30), said.gop);
    try testing.expectEqual(@as(u32, 1), said.references);
    try testing.expectEqual(types.VEINFO_OWN_HEADERS | types.VEINFO_CABAC, said.flags);
    try testing.expectEqual(@as(u32, 9 * 400 + 4096), said.largest_packet);
    // The bit rate and the period of key pictures as asked.
    const output = firmware.handle_ports[mmal.PORT_OUTPUT];
    try testing.expectEqual(@as(u32, 2_000_000), fw.param(output, mmal.PARAMETER_VIDEO_BIT_RATE).?.value[0]);
    try testing.expectEqual(@as(u32, 30), fw.param(output, mmal.PARAMETER_INTRAPERIOD).?.value[0]);

    const source = firmware.Source.make();
    try testing.expectEqual(types.VDERR_OK, VideoCore.feed(encoder, &pictureOf(&source, 1_000, types.VEPIC_AUTO)));
    try testing.expectEqual(types.VDERR_OK, VideoCore.feed(encoder, &pictureOf(&source, 41_000, types.VEPIC_AUTO)));
    // The key picture, the parameter sets in front of its units.
    var packet: types.VideoEncPacket = .{};
    try testing.expectEqual(types.VDERR_OK, VideoCore.receive(encoder, &packet));
    const key_bytes = firmware.key_pieces[0] + firmware.key_pieces[1];
    try testing.expectEqual(types.VEPKT_KEY, packet.flags);
    try testing.expectEqual(@as(u32, 0), packet.number);
    try testing.expectEqual(@as(u64, 1_000), packet.time);
    try testing.expectEqual(key_bytes, packet.coded);
    try testing.expectEqual(@as(u32, firmware.sps_pps.len) + key_bytes, packet.length);
    try testing.expectEqualSlices(u8, &firmware.sps_pps, packet.data.?[0..firmware.sps_pps.len]);
    for (packet.data.?[firmware.sps_pps.len..packet.length], 0..) |byte, offset| try testing.expectEqual(@as(u8, @truncate(offset)), byte);
    var kept = packet;
    // The picture after it, lent as the session has it, while the key
    // picture is still out.
    var second: types.VideoEncPacket = .{};
    try testing.expectEqual(types.VDERR_OK, VideoCore.receive(encoder, &second));
    try testing.expectEqual(@as(u32, 0), second.flags);
    try testing.expectEqual(@as(u32, 1), second.number);
    try testing.expectEqual(@as(u64, 41_000), second.time);
    try testing.expectEqual(firmware.other_bytes, second.length);
    try testing.expectEqual(second.length, second.coded);
    try testing.expectEqual(@as(u8, 0x81), second.data.?[0]);
    VideoCore.release(encoder, &second);
    try testing.expectEqual(@as(u32, 0), second.private);
    try testing.expectEqual(types.VDERR_NEED_DATA, VideoCore.receive(encoder, &packet));

    // A key picture asked for while the last is still lent: its
    // parameter sets wait for the block, then go in front of it.
    try testing.expectEqual(types.VDERR_OK, VideoCore.feed(encoder, &pictureOf(&source, 81_000, types.VEPIC_KEY)));
    try testing.expectEqual(types.VDERR_FULL, VideoCore.receive(encoder, &packet));
    VideoCore.release(encoder, &kept);
    try testing.expectEqual(types.VDERR_OK, VideoCore.receive(encoder, &packet));
    try testing.expectEqual(types.VEPKT_KEY, packet.flags);
    try testing.expectEqual(@as(u32, 2), packet.number);
    try testing.expectEqual(@as(u64, 81_000), packet.time);
    try testing.expectEqualSlices(u8, &firmware.sps_pps, packet.data.?[0..firmware.sps_pps.len]);
    VideoCore.release(encoder, &packet);

    // The end: nothing more once every packet is out.
    VideoCore.flush(encoder);
    try testing.expectEqual(@as(u32, 1), fw.eos_in);
    try testing.expectEqual(types.VDERR_NEED_DATA, VideoCore.receive(encoder, &packet));
    // A picture after it starts the stream again: a key picture, the
    // parameter sets in front.
    try testing.expectEqual(types.VDERR_OK, VideoCore.feed(encoder, &pictureOf(&source, 121_000, types.VEPIC_AUTO)));
    try testing.expectEqual(types.VDERR_OK, VideoCore.receive(encoder, &packet));
    try testing.expectEqual(types.VEPKT_KEY, packet.flags);
    try testing.expectEqual(@as(u32, 3), packet.number);
    try testing.expectEqualSlices(u8, &firmware.sps_pps, packet.data.?[0..firmware.sps_pps.len]);
    // Closed with a packet still lent: it goes with the encoder.
    VideoCore.close(encoder);
    try testing.expectEqual(@as(u32, 0), fw.errors);
    try testing.expect(fw.destroyed and fw.closed);
    try rig.down();
}

test "the parameters as the firmware's session takes them" {
    const qp: types.VideoEncParams = .{ .width = 640, .height = 480, .format = types.VEFMT_I420, .preset = types.VEPRESET_SPEED, .profile = 77 };
    const wanted = paramsOf(&qp).?;
    try testing.expectEqual(firmware.RateControl.constant_qp, wanted.rate_control);
    try testing.expectEqual(@as(u8, 22), wanted.qp_i);
    try testing.expectEqual(@as(u8, 24), wanted.qp_p);
    try testing.expectEqual(firmware.Format.i420, wanted.format);
    try testing.expectEqual(@as(u32, 60), wanted.gop);
    try testing.expectEqual(@as(u32, 77), wanted.profile);
    // CABAC at the fastest preset too.
    const said: firmware.Info = .{ .profile = 77, .level = 30 };
    try testing.expectEqual(types.VEINFO_OWN_HEADERS | types.VEINFO_CABAC, infoOf(&said, &wanted).flags);
    const asked: types.VideoEncParams = .{ .width = 640, .height = 480, .rate_control = types.VERC_CQP, .qp_i = 30, .qp_p = 33 };
    try testing.expectEqual(@as(u8, 30), paramsOf(&asked).?.qp_i);
    try testing.expectEqual(@as(u8, 33), paramsOf(&asked).?.qp_p);
    const held: types.VideoEncParams = .{ .width = 640, .height = 480, .rate_control = types.VERC_CBR, .bit_rate = 4_000_000, .gop = 1 };
    try testing.expectEqual(firmware.RateControl.constant, paramsOf(&held).?.rate_control);
    try testing.expectEqual(@as(u32, 1), paramsOf(&held).?.gop);
    const p010: types.VideoEncParams = .{ .width = 640, .height = 480, .format = types.VEFMT_P010 };
    try testing.expectEqual(@as(?firmware.Params, null), paramsOf(&p010));
    try testing.expectEqual(types.VDERR_CORRUPT, codeOf(error.Failed));
    try testing.expectEqual(types.VDERR_FULL, codeOf(error.Full));
}

test "without vchiq.resource there is no engine" {
    var fw: firmware.Firmware = undefined;
    var rig = try firmware.Rig.up(&fw, false);
    defer kexec.deinit();
    rig.vb.firmware_encoder = true;
    var err: u32 = 99;
    try testing.expectEqual(@as(?*types.VideoEncoder, null), opening.openWith(VideoCore, rig.vb, &small, &err));
    try testing.expectEqual(types.VDERR_NO_ENGINE, err);
    try rig.down();
}
