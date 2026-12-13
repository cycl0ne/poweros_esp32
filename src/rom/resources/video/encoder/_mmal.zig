// SPDX-License-Identifier: MPL-2.0
//! An H.264 encoder on the BCM2711, behind the VideoCore's firmware: its
//! MMAL component "ril.video_encode", reached through vchiq.resource
//! (sdk.hardware.mmal) - the Raspberry Pi 4B's and the Compute Module
//! 4's. The resource's encoding calls hand an encoder on this chip to
//! `_videocore.zig`, which maps their types onto these: `open`, `feed`,
//! `receive`, `release`, `flush`, `info` and `close`, with `Params`,
//! `Picture`, `Packet` and `Info`. The
//! decoder of the same firmware is `decoder/_mmal.zig`; both speak
//! through mmal's `Client`.
//!
//! **The component** is made when the encoder is opened. Its input takes
//! raw pictures in a format from the firmware's own list
//! (SUPPORTED_ENCODINGS): the caller's where the list has it, NV12 and
//! I420 for each other, rearranged as they are copied; an RGB format the
//! list lacks is refused. The rows are as the firmware lays them out: a
//! pitch of whole 32 pixels (64 for I420, so that its colour rows are of
//! whole 32 bytes), the planes whole macroblocks high, the picture its
//! crop. Its output gives H.264 in Annex B form, each unit after a start
//! code, Main or High and always CABAC (Baseline is refused, see
//! `mmalProfile`): profile and level, the rate control - a fixed QP, or a bit rate
//! held on average or picture by picture - the frame rate, the pictures
//! from one key picture to the next; the parameter sets in a buffer of
//! their own (BUFFER_FLAG_CONFIG), again before every key picture, the
//! frame rate in the sequence's VUI.
//!
//! **A picture fed** is copied into one of the input buffers here, in the
//! firmware's layout - its last column and row repeated to whole
//! macroblocks - and handed over: its message, then its bytes as a bulk
//! the firmware reads. A buffer is free again once the component handed
//! it back and the firmware read the bulk. Feeding waits while every
//! buffer is out, unless a packet is waiting to be received: then it says
//! `error.Full`. A picture asked to be a key picture has the firmware
//! asked for one first (VIDEO_REQUEST_I_FRAME).
//!
//! **A packet** comes in output buffers' messages, its bytes in a bulk
//! the firmware writes, or in the message itself when they are few. A
//! picture larger than a buffer comes over several, the last with
//! BUFFER_FLAG_FRAME_END: they are joined into one packet. The parameter
//! sets are a packet of their own, marked `config`. Each packet is held
//! in a block of its own here, grown as a packet needs, until the caller
//! released it. The firmware gives back each picture's time with its
//! packet; a packet without one takes the time of the oldest picture fed
//! whose packet has not come. As with the decoder, an output buffer's
//! bytes are taken as it comes, while an answer is waited for too (the
//! client's `on_buffer`): a bulk left untaken holds the firmware up. One
//! that comes while every packet here is held waits for one to be
//! released, and so does every buffer after it that brings bytes - the
//! end's eight among them, and an input buffer's, should the firmware
//! give one back with a length: the firmware pairs its bulks with ours
//! in the order its messages came (`codec/_mmal.zig`).
//!
//! **An output buffer's context** - the round of buffers and the
//! buffer's number - is never 0. With a buffer of context 0 among them
//! the firmware gave some packets back as events (EVENT_TO_HOST, cmd 0,
//! the packet's length) in place of the buffer, at 1080p one picture in
//! a few hundred, and its service stopped answering once the component
//! was destroyed: no other component was made until the chip was
//! started again. An event of cmd 0 is such a packet: lost to the
//! stream, which fails with it. One over 256 bytes owes a bulk
//! (`codec/_mmal.zig`), which the firmware did not send in its place
//! among the buffers' after it, and which is not taken here.
//!
//! **The firmware's memory** holds a copy of every buffer a port has,
//! besides the pictures it codes from: two input buffers - a picture is
//! copied in while the one before is coded, and a third is no faster -
//! three output buffers, under 30 MiB at 1080p. The decoder's session at
//! 1080p takes some 42 MiB, and a firmware left 48 MiB of its 76
//! (`gpu_mem` in config.txt) refuses the second of the two: a film
//! decoded and encoded at once on the chip wants more of it.
//!
//! **The end** (`flush`) is an empty input buffer with BUFFER_FLAG_EOS:
//! the packets of every picture fed come out, then the output's own end.
//! A picture fed after that starts the ports over first.

const sdk = @import("sdk");
const exec = sdk.exec;
const types = sdk.resources.video;
const vchiq = sdk.resources.vchiq;
const mmal = sdk.hardware.mmal;
const ExecBase = sdk.interface.exec.ExecBase;
const VchiqBase = sdk.interface.vchiq.VchiqBase;
const VideoBase = @import("../video_base.zig").VideoBase;
const firmware = @import("../codec/_mmal.zig");

/// The sizes the firmware's encoder takes, each way, in pixels.
pub const least_side: u32 = 32;
pub const most_side: u32 = 1920;
/// The bit rates it takes, in bits a second.
pub const least_rate: u32 = 25_000;
pub const most_rate: u32 = 25_000_000;

/// The input buffers: as many as the firmware asks for, and at least and
/// at most these. Two keep the firmware coding as fast as three do, and
/// each one more is a picture's bytes in its own memory.
const in_least = 2;
const most_inputs = 6;
/// The output buffers handed to the firmware, at the least, and the bytes
/// each holds at the least: a 1080p key picture at the highest rate fits
/// one. A picture larger comes over several all the same.
const out_least = 3;
const out_bytes: u32 = 512 * 1024;
/// The packets kept here at once, being filled, ready or lent.
const most_packets = 16;
/// Output buffers that came while no packet was free.
const most_pending = 8;
/// Pictures fed whose packets have not come, by their times.
const most_fed = 32;
/// The firmware's encodings read from SUPPORTED_ENCODINGS, at most.
const most_encodings = 64;
/// How long the component is waited for: an input buffer back, the last
/// packets; a bulk; a step of a wait.
const wait_us: u64 = 3_000_000;
const bulk_us: u64 = 1_000_000;
const step_us: u64 = 10_000;

// --- the shape the resource's calls use -------------------------------------

/// A picture's pixels, as the caller hands them in.
pub const Format = enum(u32) {
    /// A plane of brightness, then one of the two colour differences side
    /// by side, Cb first, at half the size each way.
    nv12,
    /// A plane of brightness, then one of Cb, then one of Cr, each at half
    /// the size each way.
    i420,
    /// Three bytes a pixel: red, green, blue.
    rgb24,
    /// Three bytes a pixel: blue, green, red.
    bgr24,
    /// Four bytes a pixel: red, green, blue, and one not read.
    rgba32,
    /// Four bytes a pixel: blue, green, red, and one not read - an ARGB
    /// pixel read as a little-endian word.
    bgra32,

    /// The firmware's name for it.
    pub fn encoding(format: Format) u32 {
        return switch (format) {
            .nv12 => mmal.ENCODING_NV12,
            .i420 => mmal.ENCODING_I420,
            .rgb24 => mmal.ENCODING_RGB24,
            .bgr24 => mmal.ENCODING_BGR24,
            .rgba32 => mmal.ENCODING_RGBA,
            .bgra32 => mmal.ENCODING_BGRA,
        };
    }

    /// Its bit in `Info.formats`.
    pub fn bit(format: Format) u32 {
        return @as(u32, 1) << @intCast(@intFromEnum(format));
    }

    /// The bytes of a pixel in its first plane.
    pub fn pixelBytes(format: Format) u32 {
        return switch (format) {
            .nv12, .i420 => 1,
            .rgb24, .bgr24 => 3,
            .rgba32, .bgra32 => 4,
        };
    }

    fn planar(format: Format) bool {
        return format == .nv12 or format == .i420;
    }
};

/// How the bits are spent.
pub const RateControl = enum(u32) {
    /// Every picture at a fixed QP: `qp_i` for the key pictures, `qp_p`
    /// for the others.
    constant_qp,
    /// `bit_rate` on average, each picture's size free around it.
    average,
    /// `bit_rate` held picture by picture.
    constant,
};

/// What a picture is to be coded as.
pub const Kind = enum(u32) {
    /// As the firmware's period of key pictures (`Params.gop`) says.
    auto,
    /// A key picture: the firmware is asked for one before it takes this
    /// picture.
    key,
    /// Not asked to be a key picture; the firmware's period still decides,
    /// as for `auto`: it has no way to be told otherwise.
    not_key,
};

/// What an encoder is opened with.
pub const Params = struct {
    /// The codec, as the resource names codecs: VDCODEC_H264 alone here.
    codec: u32 = types.VDCODEC_H264,
    /// The picture's size, each even and from `least_side` to
    /// `most_side`.
    width: u32,
    height: u32,
    /// Pictures a second, `rate_num / rate_den`: what a bit rate is spread
    /// over, the level is chosen for, and the stream says (its VUI).
    rate_num: u32 = 30,
    rate_den: u32 = 1,
    /// What the pictures fed are in.
    format: Format = .nv12,
    rate_control: RateControl = .average,
    /// The QPs under `constant_qp`, 0 to 51.
    qp_i: u8 = 26,
    qp_p: u8 = 26,
    /// The bits a second under `average` and `constant`, from
    /// `least_rate` to `most_rate`.
    bit_rate: u32 = 10_000_000,
    /// The decoder's buffer in bits: not used, the firmware keeps its own
    /// model of it.
    buffer_bits: u32 = 0,
    /// Pictures from one key picture to the next: 0 for the first picture
    /// alone.
    gop: u32 = 60,
    /// H.264's profile_idc: 77 (Main) or 100 (High); 0 for High.
    profile: u32 = 0,
    /// H.264's level_idc - 10 for 1, 9 for 1b, 11 for 1.1 ... 51 for 5.1;
    /// 0 for the lowest the size, the rate and the bit rate fit.
    level: u32 = 0,
    /// 0 to 3, fastest to best; every one CABAC.
    preset: u32 = 1,
    /// None is taken yet.
    flags: u32 = 0,
};

/// A picture fed: its planes as `Params.format` says - NV12 brightness
/// and the colour pairs, I420 brightness, Cb and Cr, RGB its one plane -
/// each `pitches[n]` bytes from one row to the next.
pub const Picture = struct {
    planes: [3]?[*]const u8 = @splat(null),
    pitches: [3]u32 = @splat(0),
    /// Its time in microseconds, given back with its packet.
    time: u64 = 0,
    kind: Kind = .auto,
    /// Not used: the firmware has no QP for one picture.
    qp: u8 = 0,
};

/// A packet `receive` lends: `bytes` bytes of H.264 at `data`, each unit
/// after a start code, until `release` gives it back.
pub const Packet = struct {
    data: ?[*]const u8 = null,
    bytes: u32 = 0,
    /// The time of the picture it holds; for parameter sets, of the
    /// picture they come before.
    time: u64 = 0,
    /// A key picture: the decoder may start at it.
    key: bool = false,
    /// The parameter sets, SPS and PPS, and no picture.
    config: bool = false,
    /// The session's: which of its packets this is, from 1.
    slot: u32 = 0,
};

/// What an encoder writes and takes, as `info` says.
pub const Info = struct {
    /// H.264's profile_idc and level_idc the stream says.
    profile: u32 = 0,
    level: u32 = 0,
    /// The picture as the stream codes it, whole macroblocks.
    coded_width: u32 = 0,
    coded_height: u32 = 0,
    /// What a picture's width and height are a multiple of.
    size_align: u32 = 2,
    /// The firmware's own rows: the pitch in pixels and the rows of a
    /// plane it takes a picture in, and the format; the caller's is
    /// copied into them.
    pitch: u32 = 0,
    rows: u32 = 0,
    firmware_format: Format = .nv12,
    /// The formats the firmware lists, a `Format.bit` each.
    formats: u32 = 0,
    /// The most bytes one packet may hold.
    largest_packet: u32 = 0,
    /// The firmware writes the parameter sets itself, as packets of
    /// their own (`Packet.config`).
    own_headers: bool = true,
    /// It writes them again before every key picture.
    headers_repeated: bool = false,
};

/// Why a call failed.
pub const Error = error{
    /// No queue to the firmware or no encoder in it, or the service
    /// closed.
    NoEngine,
    /// A codec, size, rate, format, profile or level the firmware's
    /// encoder does not take.
    Unsupported,
    /// No memory for the encoder or its buffers.
    NoMemory,
    /// `feed`: every input buffer is with the firmware and a packet waits
    /// - receive it first - or every packet here is lent and the firmware
    /// has more - release one first; `receive`: every packet here is lent
    /// and the firmware has more - release one first; `feed` after
    /// `flush`: the last packets are still to be received.
    Full,
    /// The component reported an error, or did not answer in time.
    Failed,
};

// --- the session --------------------------------------------------------------

const InSlot = struct {
    memory: ?*anyopaque = null,
    data: [*]u8 = undefined,
    /// The component has its buffer; the firmware has not read its bulk.
    with_vpu: bool = false,
    bulk: vchiq.VchiqBulk = .{},

    fn free(slot: *const InSlot) bool {
        return !slot.with_vpu and (slot.bulk.size == 0 or slot.bulk.done.signalled != 0);
    }
};

const SlotState = enum(u8) { free, filling, ready, lent };

/// A packet's block: `capacity` bytes at `data`, on a 64-byte boundary in
/// `memory`, which is `size` bytes.
const Slot = struct {
    memory: ?*anyopaque = null,
    size: usize = 0,
    data: [*]u8 = undefined,
    capacity: u32 = 0,
    length: u32 = 0,
    time: u64 = 0,
    timed: bool = false,
    key: bool = false,
    config: bool = false,
    state: SlotState = .free,
};

/// No packet is being filled.
const none: u32 = most_packets;

/// An encoder on the firmware: what `open` gives and the other calls take.
pub const Session = struct {
    vb: *VideoBase,
    vq: *VchiqBase = undefined,
    client: mmal.Client = undefined,
    service_open: bool = false,
    component: u32 = 0,
    made: bool = false,
    enabled: bool = false,
    control: mmal.PortInfo = undefined,
    input: mmal.PortInfo = undefined,
    output: mmal.PortInfo = undefined,
    failed: ?Error = null,
    /// What the caller feeds and what the firmware is given.
    format: Format = .nv12,
    firmware_format: Format = .nv12,
    formats: u32 = 0,
    width: u32 = 0,
    height: u32 = 0,
    /// The firmware's layout: its pitch in pixels and rows, and the bytes
    /// of a picture in it.
    pitch: u32 = 0,
    rows: u32 = 0,
    picture_bytes: u32 = 0,
    profile_idc: u32 = 0,
    level_idc: u32 = 0,
    headers_repeated: bool = false,
    largest: u32 = 0,
    in_count: u32 = 0,
    /// The bytes of an input buffer's block here: its port's buffer size,
    /// which a picture's bytes fill and an input buffer given back with a
    /// length fits.
    in_bytes: u32 = 0,
    in_slots: [most_inputs]InSlot = @splat(.{}),
    /// The output buffers' round: a buffer of an earlier one that comes
    /// back is not handed to the component again.
    generation: u32 = 0,
    out_count: u32 = 0,
    slots: [most_packets]Slot = @splat(.{}),
    filling: u32 = none,
    ready: [most_packets]u8 = undefined,
    ready_first: u32 = 0,
    ready_count: u32 = 0,
    /// Buffers given back whose bytes wait, in the order they came: the
    /// first for a packet to be free, the rest behind it.
    pending: [most_pending]mmal.BufferMessage = undefined,
    pending_count: u32 = 0,
    fed: [most_fed]u64 = undefined,
    fed_first: u32 = 0,
    fed_count: u32 = 0,
    /// `flush` was called: the end goes in once an input buffer is free
    /// (`eos_pending`), and comes out (`ended`).
    draining: bool = false,
    eos_pending: bool = false,
    ended: bool = false,
    /// The next picture is asked to be a key picture: the first after the
    /// ports started over.
    key_next: bool = false,
    /// The session ends: what comes is taken and dropped.
    stopping: bool = false,
    /// The bulk an output buffer's bytes come in, one at a time: here and
    /// not on the stack, for one that does not end in time is still out.
    rx_bulk: vchiq.VchiqBulk = .{},
    /// The end of stream's eight bytes, which the firmware sends as a bulk
    /// of their own: into a line of their own in here.
    scratch: [192]u8 = undefined,

    fn sys(session: *Session) *ExecBase {
        return session.vb.sys_base;
    }

    fn log(session: *Session, comptime fmt: [:0]const u8, args: anytype) void {
        exec.kprintf(session.sys(), "%s: the H.264 encoder: " ++ fmt ++ "\n", .{types.VIDEONAME} ++ args);
    }

    fn fail(session: *Session, why: Error) void {
        if (session.failed == null) session.failed = why;
    }

    // --- opening ------------------------------------------------------------

    /// The component made and its ports set and enabled, the output's
    /// buffers handed over, the input's made.
    fn start(session: *Session, params: *const Params) Error!void {
        const sys_base = session.sys();
        session.vq = @ptrCast(sys_base.OpenResource(vchiq.VCHIQNAME) orelse return error.NoEngine);
        const opened = session.client.open(session.vq);
        if (opened != vchiq.VCHIQERR_OK) {
            session.log("the firmware's mmal service did not open (%u)", .{opened});
            return error.NoEngine;
        }
        session.service_open = true;
        session.client.on_buffer = &bufferDuringCall;
        session.client.on_buffer_context = session;
        var reply: mmal.ComponentCreateReply = undefined;
        const created = session.client.create("ril.video_encode", 0, &reply);
        if (created != vchiq.VCHIQERR_OK) {
            session.log("the firmware did not answer for ril.video_encode (%u)", .{created});
            return error.NoEngine;
        }
        if (reply.status != mmal.STATUS_SUCCESS) {
            session.log("the firmware made no ril.video_encode: %u, %s", .{ reply.status, firmware.statusName(reply.status) });
            return error.NoEngine;
        }
        session.component = reply.component_handle;
        session.made = true;
        const handle = session.component;
        const control = session.client.portInfo(handle, mmal.PORT_CONTROL, 0, &session.control);
        if (control != mmal.STATUS_SUCCESS) return session.broken("its control port", control);
        const input = session.client.portInfo(handle, mmal.PORT_INPUT, 0, &session.input);
        if (input != mmal.STATUS_SUCCESS) return session.broken("its input", input);
        const output = session.client.portInfo(handle, mmal.PORT_OUTPUT, 0, &session.output);
        if (output != mmal.STATUS_SUCCESS) return session.broken("its output", output);
        session.formats = session.listedFormats();
        session.firmware_format = pickFormat(session.format, session.formats) orelse {
            session.log("the firmware takes no picture as %u (its formats %x)", .{ @intFromEnum(session.format), session.formats });
            return error.Unsupported;
        };
        // On the control port, as the firmware has them: no output
        // buffer holds bytes of two pictures; the parameter sets in a
        // buffer of their own.
        session.option(session.control.port_handle, mmal.PARAMETER_MINIMISE_FRAGMENTATION, 1);
        session.option(session.control.port_handle, mmal.PARAMETER_VIDEO_ENCODE_HEADERS_WITH_FRAME, 0);
        try session.setInput(params);
        try session.setOutput(params);
        try session.setStream(params);
        const enabled = session.client.component(mmal.MSG_COMPONENT_ENABLE, handle);
        if (enabled != mmal.STATUS_SUCCESS) return session.broken("enabled", enabled);
        session.enabled = true;
        session.in_bytes = @max(session.input.port.buffer_size, session.picture_bytes);
        for (session.in_slots[0..session.in_count]) |*slot| {
            const memory = sys_base.AllocMem(session.in_bytes + 64, exec.MEMF_ANY | exec.MEMF_CLEAR | exec.MEMF_SYSTEM) orelse return error.NoMemory;
            slot.memory = memory;
            slot.data = @ptrFromInt((@intFromPtr(memory) + 63) & ~@as(usize, 63));
        }
        const output_on = session.client.portAction(&session.output, mmal.ACTION_ENABLE);
        if (output_on != mmal.STATUS_SUCCESS) return session.broken("its output enabled", output_on);
        const input_on = session.client.portAction(&session.input, mmal.ACTION_ENABLE);
        if (input_on != mmal.STATUS_SUCCESS) return session.broken("its input enabled", input_on);
        session.handOutputs();
        if (session.failed) |why| return why;
    }

    /// A step the component refused, said with its status: no engine to
    /// encode with here, and the next encoder is tried.
    fn broken(session: *Session, what: [*:0]const u8, status: u32) Error {
        session.log("ril.video_encode refused %s: %u, %s", .{ what, status, firmware.statusName(status) });
        return error.NoEngine;
    }

    /// The input's formats from the firmware's list, a `Format.bit` each;
    /// I420 alone when it gives no list, or none of these.
    fn listedFormats(session: *Session) u32 {
        var words: [most_encodings]u32 = undefined;
        const bytes: [*]u8 = @ptrCast(&words);
        var length: u32 = 0;
        const status = session.client.getParameter(session.component, session.input.port_handle, mmal.PARAMETER_SUPPORTED_ENCODINGS, bytes[0 .. words.len * 4], &length);
        if (status != mmal.STATUS_SUCCESS and status != mmal.STATUS_ENOSPC) {
            session.log("no list of input formats (%u, %s): I420 taken", .{ status, firmware.statusName(status) });
            return Format.i420.bit();
        }
        const formats = formatsOf(words[0..@min(length / 4, words.len)]);
        if (formats == 0) session.log("no input format known in the firmware's list: I420 taken", .{});
        return if (formats == 0) Format.i420.bit() else formats;
    }

    /// The input port set: the firmware's format, the picture's size and
    /// crop, then its buffers as many and as large as the firmware says.
    fn setInput(session: *Session, params: *const Params) Error!void {
        const port = &session.input;
        port.format.type = mmal.ES_TYPE_VIDEO;
        port.format.encoding = session.firmware_format.encoding();
        port.format.encoding_variant = 0;
        port.format.bitrate = 0;
        port.format.flags = 0;
        port.format.extradata_size = 0;
        port.es = .{
            .width = pitchFor(session.firmware_format, session.width),
            .height = alignUp(session.height, 16),
            .crop = .{ .width = @intCast(session.width), .height = @intCast(session.height) },
            .frame_rate = .{ .num = @intCast(params.rate_num), .den = @intCast(params.rate_den) },
            .par = .{ .num = 1, .den = 1 },
        };
        port.port.buffer_num = in_least;
        port.port.buffer_size = pictureBytes(session.firmware_format, port.es.width, port.es.height);
        const format = session.client.setPort(port);
        if (format != mmal.STATUS_SUCCESS) return session.refused("its input's format", format);
        // The layout as the firmware has it now: a pitch or rows it
        // rounded up are what it reads the pictures with.
        session.pitch = @max(port.es.width, pitchFor(session.firmware_format, session.width));
        session.rows = @max(port.es.height, alignUp(session.height, 16));
        session.picture_bytes = pictureBytes(session.firmware_format, session.pitch, session.rows);
        session.in_count = @min(@max(port.port.buffer_num_min, in_least), most_inputs);
        port.es.width = session.pitch;
        port.es.height = session.rows;
        port.port.buffer_num = session.in_count;
        port.port.buffer_size = @max(session.picture_bytes, port.port.buffer_size_min);
        const buffers = session.client.setPort(port);
        if (buffers != mmal.STATUS_SUCCESS) return session.refused("its input's buffers", buffers);
    }

    /// The output port set: H.264 at the picture's size, the bit rate
    /// where one is held, then its buffers.
    fn setOutput(session: *Session, params: *const Params) Error!void {
        const port = &session.output;
        port.format.type = mmal.ES_TYPE_VIDEO;
        port.format.encoding = mmal.ENCODING_H264;
        port.format.encoding_variant = 0;
        port.format.bitrate = if (params.rate_control == .constant_qp) 0 else params.bit_rate;
        port.format.flags = 0;
        port.format.extradata_size = 0;
        port.es = .{
            .width = session.width,
            .height = alignUp(session.height, 16),
            .crop = .{ .width = @intCast(session.width), .height = @intCast(session.height) },
            .frame_rate = .{ .num = @intCast(params.rate_num), .den = @intCast(params.rate_den) },
            .par = .{ .num = 1, .den = 1 },
        };
        port.port.buffer_num = out_least;
        port.port.buffer_size = out_bytes;
        const format = session.client.setPort(port);
        if (format != mmal.STATUS_SUCCESS) return session.refused("its output's format", format);
        port.port.buffer_num = @max(@max(port.port.buffer_num_min, port.port.buffer_num_recommended), out_least);
        port.port.buffer_size = @max(@max(port.port.buffer_size_min, port.port.buffer_size_recommended), out_bytes);
        const buffers = session.client.setPort(port);
        if (buffers != mmal.STATUS_SUCCESS) return session.refused("its output's buffers", buffers);
    }

    /// The stream's parameters, on the output port: those the stream is
    /// wrong without are required, the rest asked for.
    fn setStream(session: *Session, params: *const Params) Error!void {
        const port = session.output.port_handle;
        const level = levelOf(session.level_idc).?;
        const profile: mmal.VideoProfile = .{ .profile = mmalProfile(session.profile_idc).?, .level = level.mmal };
        try session.required("the profile and level", session.client.setParameter(session.component, port, mmal.PARAMETER_PROFILE, asBytes(&profile)));
        try session.required("the period of key pictures", session.client.setParameter32(session.component, port, mmal.PARAMETER_INTRAPERIOD, params.gop));
        switch (params.rate_control) {
            .constant_qp => {
                const low = @min(params.qp_i, params.qp_p);
                const high = @max(params.qp_i, params.qp_p);
                try session.required("the first QP", session.client.setParameter32(session.component, port, mmal.PARAMETER_VIDEO_ENCODE_INITIAL_QUANT, params.qp_i));
                try session.required("the least QP", session.client.setParameter32(session.component, port, mmal.PARAMETER_VIDEO_ENCODE_MIN_QUANT, low));
                try session.required("the most QP", session.client.setParameter32(session.component, port, mmal.PARAMETER_VIDEO_ENCODE_MAX_QUANT, high));
                if (params.qp_p != params.qp_i) session.option(port, mmal.PARAMETER_VIDEO_ENCODE_QP_P, params.qp_p);
            },
            .average, .constant => {
                const mode = if (params.rate_control == .average) mmal.VIDEO_RATECONTROL_VARIABLE else mmal.VIDEO_RATECONTROL_CONSTANT;
                try session.required("the rate control", session.client.setParameter32(session.component, port, mmal.PARAMETER_RATECONTROL, mode));
                try session.required("the bit rate", session.client.setParameter32(session.component, port, mmal.PARAMETER_VIDEO_BIT_RATE, params.bit_rate));
                // The quantisers left to the firmware: its floor, 20,
                // keeps a calm film under the rate, and a lower one is
                // worse - the rate spent on the calm pictures, the hard
                // ones after them left short. 120 pictures of a 1080p
                // film at 8 Mbit/s: floor 20, 6.2 Mbit/s and 42.8 dB;
                // 16, 8.0 and 41.0; 10, 8.2 and 38.3, its QP up to 44.
                // A least QP of 0 is the firmware's floor too.
            },
        }
        const rate: mmal.Fraction = .{ .num = @intCast(params.rate_num), .den = @intCast(params.rate_den) };
        const rate_set = session.client.setParameter(session.component, port, mmal.PARAMETER_VIDEO_FRAME_RATE, asBytes(&rate));
        if (rate_set != mmal.STATUS_SUCCESS) session.log("the frame rate was refused: %u, %s", .{ rate_set, firmware.statusName(rate_set) });
        session.option(port, mmal.PARAMETER_NALUNITFORMAT, mmal.VIDEO_NALUNITFORMAT_STARTCODES);
        // Before every key picture, the first among them; or else once,
        // when the output is enabled, as the firmware does by itself.
        session.headers_repeated = session.client.setParameter32(session.component, port, mmal.PARAMETER_VIDEO_ENCODE_INLINE_HEADER, 1) == mmal.STATUS_SUCCESS;
        if (session.headers_repeated) {
            session.option(session.control.port_handle, mmal.PARAMETER_VIDEO_ENCODE_HEADER_ON_OPEN, 0);
        } else {
            session.log("the parameter sets come once", .{});
        }
        session.option(port, mmal.PARAMETER_VIDEO_ENCODE_SPS_TIMING, 1);
        // CABAC at every preset, never VIDEO_ENCODE_H264_DISABLE_CABAC:
        // the firmware's CAVLC writes a broken key picture of a picture
        // with sharp edges - colour bars at 1080p - and then stops, with
        // every input buffer held, and its encoder makes nothing more
        // until the chip is started again.
    }

    /// A parameter the stream is right without: asked for, a refusal
    /// said and passed over.
    fn option(session: *Session, port_handle: u32, id: u32, value: u32) void {
        const status = session.client.setParameter32(session.component, port_handle, id, value);
        if (status != mmal.STATUS_SUCCESS) session.log("parameter %x refused: %u, %s", .{ id, status, firmware.statusName(status) });
    }

    /// A parameter the stream is wrong without: its refusal refuses the
    /// stream.
    fn required(session: *Session, what: [*:0]const u8, status: u32) Error!void {
        if (status != mmal.STATUS_SUCCESS) return session.refused(what, status);
    }

    /// A format or parameter the component refused, said with its status:
    /// what was asked for is not taken.
    fn refused(session: *Session, what: [*:0]const u8, status: u32) Error {
        session.log("ril.video_encode refused %s: %u, %s", .{ what, status, firmware.statusName(status) });
        return error.Unsupported;
    }

    // --- input ----------------------------------------------------------------

    fn freeInput(session: *Session) ?u32 {
        for (session.in_slots[0..session.in_count], 0..) |*slot, index| {
            if (slot.free()) return @intCast(index);
        }
        return null;
    }

    /// A free input buffer, waited for: null when a packet is waiting
    /// first (the caller is to take it), when an output buffer waits for
    /// a packet to be released (the firmware sends nothing until its
    /// bytes are taken), or when the component failed.
    fn waitForInput(session: *Session) ?u32 {
        const until = session.sys().UptimeUs() + wait_us;
        while (true) {
            if (session.freeInput()) |index| return index;
            session.drainPending();
            if (session.failed != null or session.ready_count > 0 or session.pending_count > 0) return null;
            if (session.sys().UptimeUs() > until) {
                session.sayStuck();
                session.fail(error.Failed);
                return null;
            }
            // A bulk the firmware read ends without a message.
            _ = session.pump(step_us);
        }
    }

    /// No input buffer back in time, said with what the session holds.
    fn sayStuck(session: *Session) void {
        var with_vpu: u32 = 0;
        var unread: u32 = 0;
        for (session.in_slots[0..session.in_count]) |*slot| {
            if (slot.with_vpu) with_vpu += 1;
            if (slot.bulk.size != 0 and slot.bulk.done.signalled == 0) unread += 1;
        }
        var lent: u32 = 0;
        for (&session.slots) |*slot| {
            if (slot.state == .lent) lent += 1;
        }
        session.log("no input buffer came back: %u of %u with the component, %u unread; packets %u lent, %u ready; %u output buffers waiting, %u handed", .{
            with_vpu, session.in_count, unread, lent, session.ready_count, session.pending_count, session.out_count,
        });
    }

    /// The input buffer `index` handed over with `length` bytes: its
    /// message, then its bytes.
    fn sendInput(session: *Session, index: u32, length: u32, flags: u32, time: i64) bool {
        const slot = &session.in_slots[index];
        var message: mmal.BufferMessage = .{
            .drvbuf = .{ .component_handle = session.component, .port_handle = session.input.port_handle, .client_context = index + 1 },
            .buffer = .{
                .data = @truncate(@intFromPtr(slot.data)),
                .alloc_size = session.input.port.buffer_size,
                .length = length,
                .flags = flags,
                .pts = time,
                .dts = mmal.TIME_UNKNOWN,
            },
        };
        message.h.context = index + 1;
        if (session.client.send(&message) != vchiq.VCHIQERR_OK) {
            session.log("an input buffer could not go", .{});
            session.fail(error.NoEngine);
            return false;
        }
        slot.with_vpu = true;
        slot.bulk = .{};
        if (length == 0) return true;
        slot.bulk = .{ .data = slot.data, .size = mmal.bulkBytes(length), .direction = vchiq.VCHIQBULK_TRANSMIT };
        const queued = session.vq.QueueBulk(session.client.service, &slot.bulk);
        if (queued != vchiq.VCHIQERR_OK) {
            slot.bulk = .{};
            session.log("a picture's bytes could not go (%u)", .{queued});
            session.fail(error.NoEngine);
            return false;
        }
        return true;
    }

    /// The end of stream handed over, once an input buffer is free.
    fn sendEos(session: *Session) void {
        if (!session.eos_pending) return;
        const index = session.freeInput() orelse return;
        session.eos_pending = false;
        _ = session.sendInput(index, 0, mmal.BUFFER_FLAG_EOS, 0);
    }

    /// After the end came out: both ports started over and the output's
    /// buffers handed anew, for the pictures fed next.
    fn restart(session: *Session) void {
        session.generation +%= 1;
        _ = session.client.portAction(&session.input, mmal.ACTION_DISABLE);
        _ = session.client.portAction(&session.output, mmal.ACTION_DISABLE);
        session.pumpAll();
        _ = session.client.portAction(&session.input, mmal.ACTION_ENABLE);
        _ = session.client.portAction(&session.output, mmal.ACTION_ENABLE);
        session.handOutputs();
        session.draining = false;
        session.eos_pending = false;
        session.ended = false;
        session.key_next = true;
        session.fed_count = 0;
    }

    // --- what the component sends ---------------------------------------------

    /// Everything waiting taken, without waiting: the pending output
    /// buffers first, as packets are free.
    fn pumpAll(session: *Session) void {
        session.drainPending();
        while (session.failed == null and session.pump(0)) {}
    }

    /// One message from the component dealt with, waiting up to `wait`
    /// for it: false when none came.
    fn pump(session: *Session, wait: u64) bool {
        var message: mmal.Message = .{};
        const got = session.client.next(&message, wait);
        if (got == vchiq.VCHIQERR_TIMEOUT) return false;
        if (got != vchiq.VCHIQERR_OK) {
            session.log("the firmware's service closed (%u)", .{got});
            session.fail(error.NoEngine);
            return false;
        }
        switch (message.header().type) {
            mmal.MSG_BUFFER_TO_HOST => session.bufferBack(message.as(mmal.BufferMessage).?),
            mmal.MSG_EVENT_TO_HOST => session.event(message.as(mmal.EventToHost).?),
            else => session.log("message %u not known", .{message.header().type}),
        }
        return true;
    }

    /// A buffer that came while an answer was waited for (the client's
    /// `on_buffer`), dealt with at once.
    fn bufferDuringCall(context: *anyopaque, message: *const mmal.Message) void {
        const session: *Session = @ptrCast(@alignCast(context));
        if (message.as(mmal.BufferMessage)) |returned| session.bufferBack(returned);
    }

    /// A buffer the component handed back, dealt with in the order the
    /// buffers came: one that brings bytes, and every output buffer, waits
    /// behind those whose bytes wait (`codec/_mmal.zig`) - the packets go
    /// out in the order they came.
    fn bufferBack(session: *Session, message: *const mmal.BufferMessage) void {
        if (session.pending_count > 0 and (firmware.bulkOf(message) != 0 or message.drvbuf.port_handle == session.output.port_handle))
            return session.hold(message);
        if (!session.dealWith(message)) session.hold(message);
    }

    /// A buffer handed back dealt with: false when it is an output buffer
    /// whose bytes wait for a packet to be free.
    fn dealWith(session: *Session, message: *const mmal.BufferMessage) bool {
        if (message.drvbuf.port_handle == session.input.port_handle) {
            session.inputBack(message);
            return true;
        }
        if (message.drvbuf.port_handle == session.output.port_handle) return session.outputBack(message);
        session.dropBytes(message);
        return true;
    }

    /// A buffer kept until its bytes can be taken, behind those kept
    /// before it.
    fn hold(session: *Session, message: *const mmal.BufferMessage) void {
        if (session.pending_count == most_pending) {
            session.log("too many packets came at once", .{});
            // The bytes of those kept, then its, taken and dropped in the
            // order they came: the firmware waits for them.
            for (session.pending[0..session.pending_count]) |*kept| session.dropBytes(kept);
            session.pending_count = 0;
            session.dropBytes(message);
            return session.fail(error.Failed);
        }
        session.pending[session.pending_count] = message.*;
        session.pending_count += 1;
    }

    /// An input buffer back: free once the firmware read its bulk too. One
    /// given back with a length brings its bytes back after it, which are
    /// taken into its own block.
    fn inputBack(session: *Session, message: *const mmal.BufferMessage) void {
        const number = message.drvbuf.client_context;
        const known = number >= 1 and number <= session.in_count;
        const bytes = firmware.bulkOf(message);
        if (bytes != 0) {
            if (known and bytes <= session.in_bytes) {
                if (!session.receiveBulk(session.in_slots[number - 1].data, bytes)) {
                    session.log("an input buffer's bytes did not come back", .{});
                    session.fail(error.NoEngine);
                }
            } else session.dropBytes(message);
        }
        if (known) session.in_slots[number - 1].with_vpu = false;
        if (message.buffer.flags & mmal.BUFFER_FLAG_TRANSMISSION_FAILED != 0) {
            session.log("the firmware could not take a picture's bytes", .{});
            session.fail(error.NoEngine);
        }
    }

    fn event(session: *Session, message: *const mmal.EventToHost) void {
        switch (message.cmd) {
            mmal.EVENT_ERROR => {
                session.log("the component failed (%u)", .{readWord(message.data[0..4])});
                session.fail(error.Failed);
            },
            0 => {
                // A packet's bytes in place of an output buffer's: the
                // packet is lost, and the stream with it.
                session.log("a packet of %u bytes came as an event (port %u), not in a buffer: lost", .{ message.length, message.port_type });
                session.fail(error.Failed);
            },
            else => session.log("event %x of %u bytes on port %u passed over", .{ message.cmd, message.length, message.port_type }),
        }
    }

    /// Whether `message` is of this round of output buffers.
    fn current(session: *Session, message: *const mmal.BufferMessage) bool {
        return (message.drvbuf.client_context >> 8) == (session.generation & 0xFF_FFFF);
    }

    /// An output buffer back: its bytes taken into a packet - false when
    /// no packet is free for them, and it is to wait; the buffer handed
    /// back, unless it is of an earlier round or the stream ended in it.
    fn outputBack(session: *Session, message: *const mmal.BufferMessage) bool {
        if (message.h.status != 0) session.log("an output buffer came back with status %u", .{message.h.status});
        if (message.buffer.cmd != 0 or message.buffer.length == 0) {
            if (message.buffer.cmd == 0 and message.buffer.flags & mmal.BUFFER_FLAG_EOS != 0) {
                // Its eight bytes come as a bulk all the same.
                const line: [*]u8 = @ptrFromInt((@intFromPtr(&session.scratch) + 63) & ~@as(usize, 63));
                if (!session.receiveBulk(line, 8)) {
                    session.log("the end of stream's bytes did not come", .{});
                    session.fail(error.NoEngine);
                    return true;
                }
                session.finishFilling();
                if (session.current(message)) session.ended = true;
            } else {
                // An event's bytes, should it bring any, are not the
                // stream's.
                session.dropBytes(message);
                if (session.current(message) and session.out_count > 0) session.giveOutput(message.drvbuf.client_context);
            }
            return true;
        }
        if (message.buffer.flags & mmal.BUFFER_FLAG_CODECSIDEINFO != 0) {
            // Side information, not the stream: its bytes taken and
            // dropped, the buffer handed back.
            session.dropBytes(message);
            if (session.current(message) and session.out_count > 0) session.giveOutput(message.drvbuf.client_context);
            return true;
        }
        if (!session.hasRoom(message.buffer.flags)) return false;
        session.take(message);
        return true;
    }

    /// The buffers whose bytes wait dealt with in the order they came, as
    /// packets are free.
    fn drainPending(session: *Session) void {
        while (session.pending_count > 0 and session.failed == null) {
            const message = session.pending[0];
            if (!session.dealWith(&message)) return;
            var at: u32 = 1;
            while (at < session.pending_count) : (at += 1) session.pending[at - 1] = session.pending[at];
            session.pending_count -= 1;
        }
    }

    /// Whether a buffer with `flags` has a packet to go into.
    fn hasRoom(session: *Session, flags: u32) bool {
        if (session.filling != none and session.slots[session.filling].config == (flags & mmal.BUFFER_FLAG_CONFIG != 0)) return true;
        return session.freeSlot() != null;
    }

    fn freeSlot(session: *Session) ?u32 {
        for (&session.slots, 0..) |*slot, index| {
            if (slot.state == .free) return @intCast(index);
        }
        return null;
    }

    /// An output buffer's bytes taken into the packet they belong to -
    /// one begun for them, or the one being filled - and the buffer handed
    /// back; the packet ready at the picture's end.
    fn take(session: *Session, message: *const mmal.BufferMessage) void {
        const flags = message.buffer.flags;
        const config = flags & mmal.BUFFER_FLAG_CONFIG != 0;
        if (session.filling != none and session.slots[session.filling].config != config) session.finishFilling();
        if (session.filling == none) {
            const index = session.freeSlot().?;
            const slot = &session.slots[index];
            slot.state = .filling;
            slot.length = 0;
            slot.timed = false;
            slot.key = false;
            slot.config = config;
            session.filling = index;
        }
        const slot = &session.slots[session.filling];
        const length = message.buffer.length;
        if (!session.grow(slot, slot.length + mmal.bulkBytes(length))) {
            session.log("no packet of %u bytes, at most %u", .{ slot.length + length, session.largest });
            // Its bytes are taken all the same: the firmware waits for
            // them.
            session.dropBytes(message);
            slot.state = .free;
            session.filling = none;
            return session.fail(error.Failed);
        }
        const into = slot.data + slot.length;
        if (message.payload_in_message != 0) {
            const copied = @min(@min(message.payload_in_message, mmal.short_data), length);
            @memcpy(into[0..copied], message.short_data[0..copied]);
        } else if (!session.receiveBulk(into, mmal.bulkBytes(length))) {
            session.log("a packet's bytes did not come", .{});
            return session.fail(error.NoEngine);
        }
        slot.length += length;
        if (!slot.timed and message.buffer.pts != mmal.TIME_UNKNOWN) {
            slot.time = @bitCast(message.buffer.pts);
            slot.timed = true;
        }
        if (flags & mmal.BUFFER_FLAG_KEYFRAME != 0) slot.key = true;
        const ends = flags & mmal.BUFFER_FLAG_EOS != 0;
        if (session.current(message) and session.out_count > 0 and !ends) session.giveOutput(message.drvbuf.client_context);
        if (flags & mmal.BUFFER_FLAG_FRAME_END != 0 or ends) session.finishFilling();
        if (ends and session.current(message)) session.ended = true;
    }

    /// The bytes of a buffer that goes into no packet received and
    /// dropped, so that the firmware goes on: into a block of their own,
    /// one bulk as the firmware sends one.
    fn dropBytes(session: *Session, message: *const mmal.BufferMessage) void {
        const size = firmware.bulkOf(message);
        if (size == 0) return;
        const memory = session.sys().AllocMem(size + 64, exec.MEMF_ANY | exec.MEMF_SYSTEM) orelse {
            session.log("no memory to take %u bytes the firmware sent", .{size});
            return session.fail(error.NoMemory);
        };
        defer session.sys().FreeMem(memory, size + 64);
        if (!session.receiveBulk(@ptrFromInt((@intFromPtr(memory) + 63) & ~@as(usize, 63)), size)) session.fail(error.NoEngine);
    }

    /// The packet being filled made ready, its time given where the
    /// firmware gave none; dropped while the session ends.
    fn finishFilling(session: *Session) void {
        if (session.filling == none) return;
        const index = session.filling;
        session.filling = none;
        const slot = &session.slots[index];
        if (slot.config) {
            if (!slot.timed) slot.time = session.oldestFed();
        } else {
            const fed = session.takeFed();
            if (!slot.timed) slot.time = fed;
        }
        if (session.stopping or slot.length == 0) {
            slot.state = .free;
            return;
        }
        slot.state = .ready;
        session.ready[(session.ready_first + session.ready_count) % most_packets] = @intCast(index);
        session.ready_count += 1;
    }

    /// A packet's block made to hold `needed` bytes: false when no
    /// packet may, or no memory was had.
    fn grow(session: *Session, slot: *Slot, needed: u32) bool {
        if (needed <= slot.capacity) return true;
        if (needed > session.largest) return false;
        const twice: u32 = @intCast(@min(@as(u64, slot.capacity) * 2, session.largest));
        const capacity: u32 = alignUp(@max(needed, twice), 4096);
        const size = @as(usize, capacity) + 64;
        const memory = session.sys().AllocMem(size, exec.MEMF_ANY | exec.MEMF_SYSTEM) orelse return false;
        const data: [*]u8 = @ptrFromInt((@intFromPtr(memory) + 63) & ~@as(usize, 63));
        if (slot.memory) |old| {
            @memcpy(data[0..slot.length], slot.data[0..slot.length]);
            session.sys().FreeMem(old, slot.size);
        }
        slot.memory = memory;
        slot.size = size;
        slot.data = data;
        slot.capacity = capacity;
        return true;
    }

    /// `size` bytes of the firmware's received at `into`, waited for.
    fn receiveBulk(session: *Session, into: [*]u8, size: u32) bool {
        session.rx_bulk = .{ .data = into, .size = size, .direction = vchiq.VCHIQBULK_RECEIVE };
        const queued = session.vq.QueueBulk(session.client.service, &session.rx_bulk);
        return queued == vchiq.VCHIQERR_OK and session.vq.WaitBulk(&session.rx_bulk, bulk_us) == vchiq.VCHIQERR_OK;
    }

    /// Every output buffer of this round handed to the component, its
    /// context the round and its number counted from 1: never 0 (see
    /// the file's header).
    fn handOutputs(session: *Session) void {
        session.out_count = session.output.port.buffer_num;
        var number: u32 = 1;
        while (number <= session.out_count) : (number += 1) session.giveOutput((session.generation & 0xFF_FFFF) << 8 | number);
    }

    fn giveOutput(session: *Session, context: u32) void {
        var message: mmal.BufferMessage = .{
            .drvbuf = .{ .component_handle = session.component, .port_handle = session.output.port_handle, .client_context = context },
            .buffer = .{ .data = context, .alloc_size = session.output.port.buffer_size },
        };
        message.h.context = context;
        if (session.client.send(&message) != vchiq.VCHIQERR_OK) session.fail(error.NoEngine);
    }

    // --- times ----------------------------------------------------------------

    fn putFed(session: *Session, time: u64) void {
        if (session.fed_count == most_fed) _ = session.takeFed();
        session.fed[(session.fed_first + session.fed_count) % most_fed] = time;
        session.fed_count += 1;
    }

    /// The oldest picture's time, taken; 0 when there is none.
    fn takeFed(session: *Session) u64 {
        if (session.fed_count == 0) return 0;
        const time = session.fed[session.fed_first];
        session.fed_first = (session.fed_first + 1) % most_fed;
        session.fed_count -= 1;
        return time;
    }

    fn oldestFed(session: *Session) u64 {
        return if (session.fed_count == 0) 0 else session.fed[session.fed_first];
    }

    // --- packets out ----------------------------------------------------------

    fn hand(session: *Session, packet: *Packet) void {
        const index = session.ready[session.ready_first];
        session.ready_first = (session.ready_first + 1) % most_packets;
        session.ready_count -= 1;
        const slot = &session.slots[index];
        slot.state = .lent;
        packet.* = .{
            .data = slot.data,
            .bytes = slot.length,
            .time = slot.time,
            .key = slot.key,
            .config = slot.config,
            .slot = @as(u32, index) + 1,
        };
    }

    // --- ending ---------------------------------------------------------------

    /// The component disabled and destroyed, the service closed, the
    /// buffers freed. Every output buffer that comes until then has its
    /// bytes taken and dropped, the waiting ones first: the firmware
    /// answers nothing while a buffer's bytes wait.
    fn end(session: *Session) void {
        const sys_base = session.sys();
        if (session.made) {
            session.failed = null;
            session.stopping = true;
            session.generation +%= 1;
            session.out_count = 0;
            for (&session.slots) |*slot| {
                if (slot.state != .filling) slot.state = .free;
            }
            session.ready_count = 0;
            session.pumpAll();
            if (session.enabled) _ = session.client.component(mmal.MSG_COMPONENT_DISABLE, session.component);
            _ = session.client.component(mmal.MSG_COMPONENT_DESTROY, session.component);
        }
        if (session.service_open) session.client.close();
        session.service_open = false;
        session.made = false;
        session.enabled = false;
        for (&session.in_slots) |*slot| {
            if (slot.memory) |memory| sys_base.FreeMem(memory, session.in_bytes + 64);
            slot.* = .{};
        }
        for (&session.slots) |*slot| {
            if (slot.memory) |memory| sys_base.FreeMem(memory, slot.size);
            slot.* = .{};
        }
    }

    // --- the picture copied ---------------------------------------------------

    /// Whether the picture's planes are there and their rows long enough.
    fn takes(session: *Session, picture: *const Picture) bool {
        const row = session.width * session.format.pixelBytes();
        if (picture.planes[0] == null or picture.pitches[0] < row) return false;
        return switch (session.format) {
            .nv12 => picture.planes[1] != null and picture.pitches[1] >= session.width,
            .i420 => picture.planes[1] != null and picture.planes[2] != null and
                picture.pitches[1] >= session.width / 2 and picture.pitches[2] >= session.width / 2,
            else => true,
        };
    }

    /// The picture copied into `into` in the firmware's layout, its last
    /// column repeated to whole macroblocks and its last row down to them.
    fn copyPicture(session: *Session, picture: *const Picture, into: [*]u8) void {
        const width: usize = session.width;
        const height: usize = session.height;
        const fill_columns: usize = alignUp(session.width, 16);
        const fill_rows: usize = @min(alignUp(session.height, 16), session.rows);
        const pitch: usize = session.pitch;
        const rows: usize = session.rows;
        if (!session.format.planar()) {
            const pixel: usize = session.format.pixelBytes();
            copyPlane(into, pitch * pixel, picture.planes[0].?, picture.pitches[0], width, height, pixel, fill_columns, fill_rows);
            return;
        }
        copyPlane(into, pitch, picture.planes[0].?, picture.pitches[0], width, height, 1, fill_columns, fill_rows);
        const chroma = into + pitch * rows;
        const half = width / 2;
        const half_rows = height / 2;
        const fill_half = fill_columns / 2;
        const fill_half_rows = fill_rows / 2;
        switch (session.firmware_format) {
            .nv12 => switch (session.format) {
                .nv12 => copyPlane(chroma, pitch, picture.planes[1].?, picture.pitches[1], half, half_rows, 2, fill_half, fill_half_rows),
                else => joinPairs(chroma, pitch, picture.planes[1].?, picture.pitches[1], picture.planes[2].?, picture.pitches[2], half, half_rows, fill_half, fill_half_rows),
            },
            else => {
                const cr = chroma + (pitch / 2) * (rows / 2);
                switch (session.format) {
                    .i420 => {
                        copyPlane(chroma, pitch / 2, picture.planes[1].?, picture.pitches[1], half, half_rows, 1, fill_half, fill_half_rows);
                        copyPlane(cr, pitch / 2, picture.planes[2].?, picture.pitches[2], half, half_rows, 1, fill_half, fill_half_rows);
                    },
                    else => splitPairs(chroma, cr, pitch / 2, picture.planes[1].?, picture.pitches[1], half, half_rows, fill_half, fill_half_rows),
                }
            },
        }
    }
};

// --- the calls --------------------------------------------------------------

/// Opens an H.264 encoder on the VideoCore's firmware.
///
/// INPUTS:
/// - `vb` - the resource's base: exec, through its `sys_base`.
/// - `params` - what is encoded and how; read during the call only.
///
/// RESULT:
/// The session, the caller's until `close`; or `error.NoEngine` without
/// vchiq.resource or the firmware's encoder, `error.Unsupported` for a
/// codec but H.264, a size, rate, format, profile or level it does not
/// take, `error.NoMemory`.
///
/// BEHAVIOR:
/// The component is made, its input set to the firmware's format for the
/// caller's (`Format`), its output to H.264 with the parameters, and both
/// enabled; the output buffers are handed over and the input buffers
/// made, each a picture's bytes in the firmware's layout. The level is
/// the lowest the size, the frame rate and the bit rate fit, unless one
/// is given.
///
/// CONTEXT:
/// - Waits: yes, for the firmware's answers.
/// - Interrupts: no.
/// - Locks: none held; the caller may hold the resource's lock.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The session and its buffers are system memory, freed by `close`.
pub fn open(vb: *VideoBase, params: *const Params) Error!*Session {
    const choice = try choose(params);
    const sys_base = vb.sys_base;
    const memory = sys_base.AllocMem(@sizeOf(Session), exec.MEMF_CLEAR | exec.MEMF_SYSTEM) orelse return error.NoMemory;
    const session: *Session = @ptrCast(@alignCast(memory));
    session.* = .{
        .vb = vb,
        .format = params.format,
        .width = params.width,
        .height = params.height,
        .profile_idc = choice.profile,
        .level_idc = choice.level,
        .largest = largestPacket(params.width, params.height),
    };
    session.start(params) catch |why| {
        session.end();
        sys_base.FreeMem(memory, @sizeOf(Session));
        return why;
    };
    return session;
}

/// Feeds a picture to the encoder.
///
/// INPUTS:
/// - `s` - the session.
/// - `picture` - its planes in the format the encoder was opened for,
///   read during the call only; its time is given back with its packet.
///
/// RESULT:
/// Nothing; or `error.Full` when every input buffer is with the firmware
/// and a packet is waiting - `receive` first - or every packet is lent
/// and the firmware has more - `release` first - or the packets of a
/// `flush` are still to be received; `error.Unsupported` for a picture
/// without its planes or with rows too short; the session's failure
/// (`error.NoEngine`, `error.Failed`) once it failed.
///
/// BEHAVIOR:
/// Waits for a free input buffer while nothing is to be received or
/// released first, then copies
/// the picture into it and hands it to the firmware. A `key` picture has
/// the firmware asked for a key picture first. After a `flush` whose
/// packets were all received, the ports are started over first.
///
/// CONTEXT:
/// - Waits: yes, for an input buffer, up to 3 seconds.
/// - Interrupts: no.
/// - Locks: none held; the caller may hold the resource's lock.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The picture stays the caller's: it is copied.
pub fn feed(session: *Session, picture: *const Picture) Error!void {
    if (session.failed) |why| return why;
    session.pumpAll();
    if (session.draining) {
        if (!session.ended or session.ready_count > 0) return error.Full;
        session.restart();
    }
    if (!session.takes(picture)) return error.Unsupported;
    const index = session.waitForInput() orelse return session.failed orelse error.Full;
    session.copyPicture(picture, session.in_slots[index].data);
    if (picture.kind == .key or session.key_next) {
        session.key_next = false;
        const status = session.client.setParameter32(session.component, session.output.port_handle, mmal.PARAMETER_VIDEO_REQUEST_I_FRAME, 1);
        if (status != mmal.STATUS_SUCCESS) session.log("a key picture was not taken (%u)", .{status});
    }
    if (!session.sendInput(index, session.picture_bytes, mmal.BUFFER_FLAG_FRAME_END, @bitCast(picture.time))) return session.failed.?;
    session.putFed(picture.time);
}

/// Lends the next packet the encoder made.
///
/// INPUTS:
/// - `s` - the session.
/// - `packet` - filled in when there is one.
///
/// RESULT:
/// True and the packet; false when none is ready yet - feed more - or,
/// after `flush`, once the last has been received; `error.Full` when
/// every packet here is lent and more are coming - release one first;
/// the session's failure once it failed.
///
/// BEHAVIOR:
/// Packets come in the order the pictures were fed, the parameter sets
/// before each key picture. After a `flush` it waits for the packets
/// still to come, and hands over the end of stream once an input buffer
/// is free.
///
/// CONTEXT:
/// - Waits: after `flush` only, up to 3 seconds for each packet.
/// - Interrupts: no.
/// - Locks: none held; the caller may hold the resource's lock.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The packet's bytes are the session's, lent until `release`.
pub fn receive(session: *Session, packet: *Packet) Error!bool {
    session.pumpAll();
    while (true) {
        if (session.failed) |why| return why;
        if (session.ready_count > 0) {
            session.hand(packet);
            return true;
        }
        if (!session.draining or session.ended) return false;
        if (session.pending_count > 0) return error.Full;
        if (session.eos_pending) {
            // Null when a packet came first, which is handed out.
            _ = session.waitForInput();
            session.sendEos();
            continue;
        }
        if (!session.pump(wait_us)) {
            session.log("the last packets did not come", .{});
            session.fail(error.Failed);
        }
    }
}

/// Gives back a packet `receive` lent.
///
/// INPUTS:
/// - `s` - the session.
/// - `packet` - as `receive` filled it in; cleared.
///
/// BEHAVIOR:
/// The packet's block is kept for a packet to come.
///
/// CONTEXT:
/// - Waits: no. - Interrupts: no. - Locks: none. - Process: a Task will do.
pub fn release(session: *Session, packet: *Packet) void {
    const slot = packet.slot;
    packet.* = .{};
    if (slot == 0 or slot > most_packets) return;
    if (session.slots[slot - 1].state == .lent) session.slots[slot - 1].state = .free;
}

/// Ends the stream: the packets of every picture fed come out.
///
/// INPUTS:
/// - `s` - the session.
///
/// RESULT:
/// Nothing; the session's failure once it failed.
///
/// BEHAVIOR:
/// The end of stream goes to the firmware once an input buffer is free -
/// now, or from `receive`, which then hands out the packets still to come
/// and says false after the last. A picture fed after that starts the
/// stream over, its parameter sets and a key picture first. A second
/// `flush` before then does nothing.
///
/// CONTEXT:
/// - Waits: for the firmware's answers to what was taken meanwhile.
/// - Interrupts: no.
/// - Locks: none held; the caller may hold the resource's lock.
/// - Process: a Task will do.
pub fn flush(session: *Session) Error!void {
    if (session.failed) |why| return why;
    if (session.draining) return;
    session.draining = true;
    session.eos_pending = true;
    session.ended = false;
    session.pumpAll();
    session.sendEos();
    if (session.failed) |why| return why;
}

/// Says what the encoder writes and takes.
///
/// INPUTS:
/// - `s` - the session.
/// - `into` - filled in.
///
/// CONTEXT:
/// - Waits: no. - Interrupts: no. - Locks: none. - Process: a Task will do.
pub fn info(session: *Session, into: *Info) void {
    into.* = .{
        .profile = session.profile_idc,
        .level = session.level_idc,
        .coded_width = alignUp(session.width, 16),
        .coded_height = alignUp(session.height, 16),
        .pitch = session.pitch,
        .rows = session.rows,
        .firmware_format = session.firmware_format,
        .formats = session.formats,
        .largest_packet = session.largest,
        .headers_repeated = session.headers_repeated,
    };
}

/// Closes an encoder: the component destroyed, its memory freed.
///
/// INPUTS:
/// - `s` - the session; gone after the call, with the packets it lent.
///
/// BEHAVIOR:
/// What the firmware still sends until its component is destroyed is
/// taken and dropped: it answers nothing while a buffer's bytes wait.
///
/// CONTEXT:
/// - Waits: yes, for the firmware's answers.
/// - Interrupts: no.
/// - Locks: none held; the caller may hold the resource's lock.
/// - Process: a Task will do.
pub fn close(session: *Session) void {
    const sys_base = session.sys();
    session.end();
    sys_base.FreeMem(session, @sizeOf(Session));
}

// --- what open decides --------------------------------------------------------

const Choice = struct { profile: u32, level: u32 };

/// The profile and level for `params`, or why it is refused.
fn choose(params: *const Params) Error!Choice {
    if (params.codec != types.VDCODEC_H264) return error.Unsupported;
    const width = params.width;
    const height = params.height;
    if (width < least_side or width > most_side or height < least_side or height > most_side) return error.Unsupported;
    if (width % 2 != 0 or height % 2 != 0) return error.Unsupported;
    if (params.rate_num == 0 or params.rate_den == 0 or params.rate_num > 0x7FFF_FFFF or params.rate_den > 0x7FFF_FFFF) return error.Unsupported;
    switch (params.rate_control) {
        .constant_qp => if (params.qp_i > 51 or params.qp_p > 51) return error.Unsupported,
        .average, .constant => if (params.bit_rate < least_rate or params.bit_rate > most_rate) return error.Unsupported,
    }
    const profile: u32 = if (params.profile == 0) 100 else params.profile;
    if (mmalProfile(profile) == null) return error.Unsupported;
    const bits: u32 = if (params.rate_control == .constant_qp) 0 else params.bit_rate;
    const level = if (params.level != 0)
        levelOf(params.level) orelse return error.Unsupported
    else
        lowestLevel(profile, width, height, params.rate_num, params.rate_den, bits) orelse return error.Unsupported;
    return .{ .profile = profile, .level = level.idc };
}

/// The firmware's profile for H.264's `profile_idc`; null for one it is
/// not asked to write. Baseline (66) is one: its CAVLC is what the
/// firmware writes broken (see `setStream`), so a Baseline stream is
/// refused here and coded elsewhere - in software, by the caller's
/// choice of module.
fn mmalProfile(profile_idc: u32) ?u32 {
    return switch (profile_idc) {
        77 => mmal.VIDEO_PROFILE_H264_MAIN,
        100 => mmal.VIDEO_PROFILE_H264_HIGH,
        else => null,
    };
}

/// A level of H.264's table A-1: its level_idc and the firmware's name
/// for it, the macroblocks a second and a picture it allows, and its bit
/// rate in 1000 bits a second (Baseline and Main; High a quarter more).
const Level = struct { idc: u32, mmal: u32, mbps: u32, frame_mbs: u32, kbits: u32 };

const levels = [_]Level{
    .{ .idc = 10, .mmal = mmal.VIDEO_LEVEL_H264_1, .mbps = 1485, .frame_mbs = 99, .kbits = 64 },
    .{ .idc = 9, .mmal = mmal.VIDEO_LEVEL_H264_1b, .mbps = 1485, .frame_mbs = 99, .kbits = 128 },
    .{ .idc = 11, .mmal = mmal.VIDEO_LEVEL_H264_11, .mbps = 3000, .frame_mbs = 396, .kbits = 192 },
    .{ .idc = 12, .mmal = mmal.VIDEO_LEVEL_H264_12, .mbps = 6000, .frame_mbs = 396, .kbits = 384 },
    .{ .idc = 13, .mmal = mmal.VIDEO_LEVEL_H264_13, .mbps = 11880, .frame_mbs = 396, .kbits = 768 },
    .{ .idc = 20, .mmal = mmal.VIDEO_LEVEL_H264_2, .mbps = 11880, .frame_mbs = 396, .kbits = 2000 },
    .{ .idc = 21, .mmal = mmal.VIDEO_LEVEL_H264_21, .mbps = 19800, .frame_mbs = 792, .kbits = 4000 },
    .{ .idc = 22, .mmal = mmal.VIDEO_LEVEL_H264_22, .mbps = 20250, .frame_mbs = 1620, .kbits = 4000 },
    .{ .idc = 30, .mmal = mmal.VIDEO_LEVEL_H264_3, .mbps = 40500, .frame_mbs = 1620, .kbits = 10000 },
    .{ .idc = 31, .mmal = mmal.VIDEO_LEVEL_H264_31, .mbps = 108000, .frame_mbs = 3600, .kbits = 14000 },
    .{ .idc = 32, .mmal = mmal.VIDEO_LEVEL_H264_32, .mbps = 216000, .frame_mbs = 5120, .kbits = 20000 },
    .{ .idc = 40, .mmal = mmal.VIDEO_LEVEL_H264_4, .mbps = 245760, .frame_mbs = 8192, .kbits = 20000 },
    .{ .idc = 41, .mmal = mmal.VIDEO_LEVEL_H264_41, .mbps = 245760, .frame_mbs = 8192, .kbits = 50000 },
    .{ .idc = 42, .mmal = mmal.VIDEO_LEVEL_H264_42, .mbps = 522240, .frame_mbs = 8704, .kbits = 50000 },
    .{ .idc = 50, .mmal = mmal.VIDEO_LEVEL_H264_5, .mbps = 589824, .frame_mbs = 22080, .kbits = 135000 },
    .{ .idc = 51, .mmal = mmal.VIDEO_LEVEL_H264_51, .mbps = 983040, .frame_mbs = 36864, .kbits = 240000 },
};

fn levelOf(level_idc: u32) ?Level {
    for (levels) |level| {
        if (level.idc == level_idc) return level;
    }
    return null;
}

/// The lowest level a stream of `profile_idc`, `width` x `height` at
/// `rate_num / rate_den` pictures a second and `bits` a second (0: not
/// held) fits - 1b passed over - or null when none does.
fn lowestLevel(profile_idc: u32, width: u32, height: u32, rate_num: u32, rate_den: u32, bits: u32) ?Level {
    const across: u64 = (width + 15) / 16;
    const down: u64 = (height + 15) / 16;
    const frame = across * down;
    const per_second = (frame * rate_num + rate_den - 1) / rate_den;
    for (levels) |level| {
        if (level.idc == 9) continue;
        if (frame > level.frame_mbs) continue;
        if (across * across > 8 * @as(u64, level.frame_mbs) or down * down > 8 * @as(u64, level.frame_mbs)) continue;
        if (per_second > level.mbps) continue;
        if (bits != 0) {
            const allowed = @as(u64, level.kbits) * 1000;
            const over = if (profile_idc == 100) @as(u64, bits) * 4 > allowed * 5 else bits > allowed;
            if (over) continue;
        }
        return level;
    }
    return null;
}

/// The most a coded picture of `width` x `height` may take: a
/// macroblock's samples uncoded and more, and the parameter sets.
fn largestPacket(width: u32, height: u32) u32 {
    return ((width + 15) / 16) * ((height + 15) / 16) * 400 + 4096;
}

/// The format the firmware is given for the caller's `format`, from the
/// formats it lists: the same, or NV12 for I420 and I420 for NV12; null
/// when it lists neither.
fn pickFormat(format: Format, formats: u32) ?Format {
    if (formats & format.bit() != 0) return format;
    return switch (format) {
        .nv12 => if (formats & Format.i420.bit() != 0) .i420 else null,
        .i420 => if (formats & Format.nv12.bit() != 0) .nv12 else null,
        else => null,
    };
}

/// The `Format.bit`s of the firmware's encodings in `codes`.
fn formatsOf(codes: []const u32) u32 {
    var formats: u32 = 0;
    for (codes) |code| {
        inline for (@typeInfo(Format).@"enum".fields) |field| {
            const format: Format = @enumFromInt(field.value);
            if (code == format.encoding()) formats |= format.bit();
        }
    }
    return formats;
}

/// The firmware's pitch in pixels for `width`: whole 32 pixels, 64 for
/// I420, whose colour rows are half as long.
fn pitchFor(format: Format, width: u32) u32 {
    return alignUp(width, if (format == .i420) 64 else 32);
}

/// The bytes of a picture in the firmware's layout: `pitch` pixels,
/// `rows` rows a plane.
fn pictureBytes(format: Format, pitch: u32, rows: u32) u32 {
    return if (format.planar()) pitch * rows / 2 * 3 else pitch * format.pixelBytes() * rows;
}

fn alignUp(value: u32, to: u32) u32 {
    return (value + to - 1) / to * to;
}

fn readWord(bytes: *const [4]u8) u32 {
    return @as(u32, bytes[0]) | @as(u32, bytes[1]) << 8 | @as(u32, bytes[2]) << 16 | @as(u32, bytes[3]) << 24;
}

fn asBytes(value: anytype) []const u8 {
    const bytes: [*]const u8 = @ptrCast(value);
    return bytes[0..@sizeOf(@TypeOf(value.*))];
}

// --- the copy ---------------------------------------------------------------

/// `rows` rows of `width` elements of `element` bytes copied from
/// `source`, each row's last element repeated out to `fill_width`, and the
/// last row repeated down to `fill_rows`.
fn copyPlane(into: [*]u8, into_pitch: usize, source: [*]const u8, source_pitch: usize, width: usize, rows: usize, element: usize, fill_width: usize, fill_rows: usize) void {
    const bytes = width * element;
    const fill_bytes = fill_width * element;
    var row: usize = 0;
    while (row < rows) : (row += 1) {
        const line = into + row * into_pitch;
        @memcpy(line[0..bytes], source[row * source_pitch ..][0..bytes]);
        repeatLast(line, bytes, fill_bytes, element);
    }
    repeatRows(into, into_pitch, rows, fill_rows, fill_bytes);
}

/// I420's colour planes woven into NV12's pairs.
fn joinPairs(into: [*]u8, into_pitch: usize, cb: [*]const u8, cb_pitch: usize, cr: [*]const u8, cr_pitch: usize, width: usize, rows: usize, fill_width: usize, fill_rows: usize) void {
    var row: usize = 0;
    while (row < rows) : (row += 1) {
        const line = into + row * into_pitch;
        const cb_row = cb + row * cb_pitch;
        const cr_row = cr + row * cr_pitch;
        var column: usize = 0;
        while (column < width) : (column += 1) {
            line[2 * column] = cb_row[column];
            line[2 * column + 1] = cr_row[column];
        }
        repeatLast(line, 2 * width, 2 * fill_width, 2);
    }
    repeatRows(into, into_pitch, rows, fill_rows, 2 * fill_width);
}

/// NV12's pairs parted into I420's colour planes, `into_pitch` each.
fn splitPairs(cb: [*]u8, cr: [*]u8, into_pitch: usize, source: [*]const u8, source_pitch: usize, width: usize, rows: usize, fill_width: usize, fill_rows: usize) void {
    var row: usize = 0;
    while (row < rows) : (row += 1) {
        const pairs = source + row * source_pitch;
        const cb_row = cb + row * into_pitch;
        const cr_row = cr + row * into_pitch;
        var column: usize = 0;
        while (column < width) : (column += 1) {
            cb_row[column] = pairs[2 * column];
            cr_row[column] = pairs[2 * column + 1];
        }
        repeatLast(cb_row, width, fill_width, 1);
        repeatLast(cr_row, width, fill_width, 1);
    }
    repeatRows(cb, into_pitch, rows, fill_rows, fill_width);
    repeatRows(cr, into_pitch, rows, fill_rows, fill_width);
}

/// A row's last element of `element` bytes, ending at `bytes`, repeated
/// out to `fill_bytes`.
fn repeatLast(line: [*]u8, bytes: usize, fill_bytes: usize, element: usize) void {
    if (bytes == 0) return;
    var at = bytes;
    while (at < fill_bytes) : (at += element) {
        @memcpy(line[at..][0..element], line[bytes - element ..][0..element]);
    }
}

/// The row before `rows` repeated down to `fill_rows`, `bytes` of it.
fn repeatRows(plane: [*]u8, pitch: usize, rows: usize, fill_rows: usize, bytes: usize) void {
    if (rows == 0) return;
    const last = plane + (rows - 1) * pitch;
    var row = rows;
    while (row < fill_rows) : (row += 1) @memcpy((plane + row * pitch)[0..bytes], last[0..bytes]);
}

// --- tests (host: ./zig build test) -----------------------------------------
//
// The firmware is played by `Firmware`, behind a vchiq.resource of the
// tests' own (`FakeBase`): it answers each request as the firmware does,
// keeps what it was sent - the requests' bytes as they went, the
// parameters, the pictures' bytes - and "encodes" each picture into the
// output buffers it holds: before a key picture the parameter sets in a
// buffer of their own (their bytes in the message), the key picture over
// two buffers (their bytes in bulks), any other picture in one; the end of
// stream an empty buffer whose eight bytes come in a bulk. The layouts are
// MMAL's as Linux's vchiq-mmal driver has them (mmal-msg.h,
// mmal-msg-port.h, mmal-msg-format.h); the parameters' ids and values are
// raspberrypi/userland's interface/mmal/mmal_parameters_video.h. The
// fake, its rig and its pictures are public for `_videocore.zig`'s tests,
// which drive the same firmware through the resource's calls.

const std = @import("std");
const testing = std.testing;
const kexec = @import("../../../libs/exec/exec.zig");
const video_init = @import("../video_init.zig");

/// The video group's parameters in the firmware's order,
/// mmal_parameters_video.h:41-110: each id the one before plus one, the
/// first the group's own.
const video_parameters = [_][]const u8{
    "DISPLAYREGION",                   "SUPPORTED_PROFILES",                   "PROFILE",
    "INTRAPERIOD",                     "RATECONTROL",                          "NALUNITFORMAT",
    "MINIMISE_FRAGMENTATION",          "MB_ROWS_PER_SLICE",                    "VIDEO_LEVEL_EXTENSION",
    "VIDEO_EEDE_ENABLE",               "VIDEO_EEDE_LOSSRATE",                  "VIDEO_REQUEST_I_FRAME",
    "VIDEO_INTRA_REFRESH",             "VIDEO_IMMUTABLE_INPUT",                "VIDEO_BIT_RATE",
    "VIDEO_FRAME_RATE",                "VIDEO_ENCODE_MIN_QUANT",               "VIDEO_ENCODE_MAX_QUANT",
    "VIDEO_ENCODE_RC_MODEL",           "EXTRA_BUFFERS",                        "VIDEO_ALIGN_HORIZ",
    "VIDEO_ALIGN_VERT",                "VIDEO_DROPPABLE_PFRAMES",              "VIDEO_ENCODE_INITIAL_QUANT",
    "VIDEO_ENCODE_QP_P",               "VIDEO_ENCODE_RC_SLICE_DQUANT",         "VIDEO_ENCODE_FRAME_LIMIT_BITS",
    "VIDEO_ENCODE_PEAK_RATE",          "VIDEO_ENCODE_H264_DISABLE_CABAC",      "VIDEO_ENCODE_H264_LOW_LATENCY",
    "VIDEO_ENCODE_H264_AU_DELIMITERS", "VIDEO_ENCODE_H264_DEBLOCK_IDC",        "VIDEO_ENCODE_H264_MB_INTRA_MODE",
    "VIDEO_ENCODE_HEADER_ON_OPEN",     "VIDEO_ENCODE_PRECODE_FOR_QP",          "VIDEO_DRM_INIT_INFO",
    "VIDEO_TIMESTAMP_FIFO",            "VIDEO_DECODE_ERROR_CONCEALMENT",       "VIDEO_DRM_PROTECT_BUFFER",
    "VIDEO_DECODE_CONFIG_VD3",         "VIDEO_ENCODE_H264_VCL_HRD_PARAMETERS", "VIDEO_ENCODE_H264_LOW_DELAY_HRD_FLAG",
    "VIDEO_ENCODE_INLINE_HEADER",      "VIDEO_ENCODE_SEI_ENABLE",              "VIDEO_ENCODE_INLINE_VECTORS",
    "VIDEO_RENDER_STATS",              "VIDEO_INTERLACE_TYPE",                 "VIDEO_INTERPOLATE_TIMESTAMPS",
    "VIDEO_ENCODE_SPS_TIMING",         "VIDEO_MAX_NUM_CALLBACKS",              "VIDEO_SOURCE_PATTERN",
    "VIDEO_ENCODE_SEPARATE_NAL_BUFS",  "VIDEO_DROPPABLE_PFRAME_LENGTH",        "VIDEO_STALL_THRESHOLD",
    "VIDEO_ENCODE_HEADERS_WITH_FRAME", "VIDEO_VALIDATE_TIMESTAMPS",            "VIDEO_STOP_ON_PAR_COLOUR_CHANGE",
};

/// Those the encoder sets, each of which the SDK has.
const encoder_parameters = [_][]const u8{
    "PROFILE",                         "INTRAPERIOD",                     "RATECONTROL",
    "NALUNITFORMAT",                   "MINIMISE_FRAGMENTATION",          "VIDEO_REQUEST_I_FRAME",
    "VIDEO_BIT_RATE",                  "VIDEO_FRAME_RATE",                "VIDEO_ENCODE_MIN_QUANT",
    "VIDEO_ENCODE_MAX_QUANT",          "VIDEO_ENCODE_INITIAL_QUANT",      "VIDEO_ENCODE_QP_P",
    "VIDEO_ENCODE_H264_DISABLE_CABAC", "VIDEO_ENCODE_HEADER_ON_OPEN",     "VIDEO_ENCODE_INLINE_HEADER",
    "VIDEO_ENCODE_SPS_TIMING",         "VIDEO_ENCODE_HEADERS_WITH_FRAME",
};

test "the video parameters' ids are the firmware's, counted from its group's first" {
    var checked: u32 = 0;
    inline for (video_parameters, 0..) |name, index| {
        if (@hasDecl(mmal, "PARAMETER_" ++ name)) {
            try testing.expectEqual(mmal.PARAMETER_GROUP_VIDEO + index, @field(mmal, "PARAMETER_" ++ name));
            checked += 1;
        }
    }
    try testing.expectEqual(@as(usize, 57), video_parameters.len);
    inline for (encoder_parameters) |name| try testing.expect(@hasDecl(mmal, "PARAMETER_" ++ name));
    try testing.expect(checked >= encoder_parameters.len + 3);
    try testing.expectEqual(@as(u32, 0x20002), mmal.PARAMETER_PROFILE);
    try testing.expectEqual(@as(u32, 0x2000B), mmal.PARAMETER_VIDEO_REQUEST_I_FRAME);
    try testing.expectEqual(@as(u32, 0x2001C), mmal.PARAMETER_VIDEO_ENCODE_H264_DISABLE_CABAC);
    try testing.expectEqual(@as(u32, 0x2002A), mmal.PARAMETER_VIDEO_ENCODE_INLINE_HEADER);
    try testing.expectEqual(@as(u32, 0x20030), mmal.PARAMETER_VIDEO_ENCODE_SPS_TIMING);
    try testing.expectEqual(@as(u32, 0x20038), mmal.PARAMETER_VIDEO_STOP_ON_PAR_COLOUR_CHANGE);
}

test "the profiles, levels, rate controls, NAL unit formats and flags are the firmware's numbers" {
    // mmal_parameters_video.h:246-278: nine H.263 profiles and sixteen
    // MPEG-4 ones before H.264's.
    const profiles = [_]u32{
        mmal.VIDEO_PROFILE_H264_BASELINE, mmal.VIDEO_PROFILE_H264_MAIN,                 mmal.VIDEO_PROFILE_H264_EXTENDED,
        mmal.VIDEO_PROFILE_H264_HIGH,     mmal.VIDEO_PROFILE_H264_HIGH10,               mmal.VIDEO_PROFILE_H264_HIGH422,
        mmal.VIDEO_PROFILE_H264_HIGH444,  mmal.VIDEO_PROFILE_H264_CONSTRAINED_BASELINE,
    };
    for (profiles, 0..) |profile, index| try testing.expectEqual(@as(u32, 9 + 16) + @as(u32, @intCast(index)), profile);
    // mmal_parameters_video.h:287-319: eight H.263 levels and nine MPEG-4
    // ones before H.264's, which are in table A-1's order, 1b after 1.
    const ordered = [_]u32{ 10, 9, 11, 12, 13, 20, 21, 22, 30, 31, 32, 40, 41, 42, 50, 51 };
    for (ordered, 0..) |level_idc, index| {
        try testing.expectEqual(@as(u32, 8 + 9) + @as(u32, @intCast(index)), levelOf(level_idc).?.mmal);
        try testing.expectEqual(level_idc, levels[index].idc);
    }
    // mmal_parameters_video.h:340-344 and 398-402.
    try testing.expectEqual(@as(u32, 1), mmal.VIDEO_RATECONTROL_VARIABLE);
    try testing.expectEqual(@as(u32, 2), mmal.VIDEO_RATECONTROL_CONSTANT);
    try testing.expectEqual(@as(u32, 1), mmal.VIDEO_NALUNITFORMAT_STARTCODES);
    // mmal-msg.h:221-245.
    try testing.expectEqual(@as(u32, 1 << 2), mmal.BUFFER_FLAG_FRAME_END);
    try testing.expectEqual(@as(u32, 1 << 3), mmal.BUFFER_FLAG_KEYFRAME);
    try testing.expectEqual(@as(u32, 1 << 5), mmal.BUFFER_FLAG_CONFIG);
    try testing.expectEqual(@as(u32, 1 << 7), mmal.BUFFER_FLAG_CODECSIDEINFO);
    try testing.expectEqual(@as(usize, 8), @sizeOf(mmal.VideoProfile));
}

test "the level: the lowest the size, the rate and the bit rate fit" {
    try testing.expectEqual(@as(u32, 40), lowestLevel(100, 1920, 1080, 30, 1, 0).?.idc);
    try testing.expectEqual(@as(u32, 42), lowestLevel(100, 1920, 1080, 60, 1, 0).?.idc);
    try testing.expectEqual(@as(u32, 31), lowestLevel(100, 1280, 720, 30, 1, 0).?.idc);
    try testing.expectEqual(@as(u32, 50), lowestLevel(100, 1920, 1920, 30, 1, 0).?.idc);
    // High's bit rate is a quarter more than Main's.
    try testing.expectEqual(@as(u32, 40), lowestLevel(100, 1920, 1080, 30, 1, 25_000_000).?.idc);
    try testing.expectEqual(@as(u32, 41), lowestLevel(77, 1920, 1080, 30, 1, 25_000_000).?.idc);
    // A picture 120 macroblocks wide needs a level whose pictures may be.
    try testing.expectEqual(@as(u32, 31), lowestLevel(66, 1920, 32, 30, 1, 0).?.idc);
    try testing.expectEqual(@as(?Level, null), lowestLevel(100, 1920, 1920, 120, 1, 0));
    try testing.expectEqual(@as(u32, 30), (try choose(&.{ .width = 720, .height = 576, .rate_num = 25, .bit_rate = 5_000_000 })).level);
    try testing.expectEqual(@as(u32, 100), (try choose(&.{ .width = 720, .height = 576 })).profile);
}

test "refused before the firmware is asked: codec, size, rate, QP, profile, level" {
    const refused = [_]Params{
        .{ .codec = types.VDCODEC_H265, .width = 640, .height = 480 },
        .{ .width = 30, .height = 480 },
        .{ .width = 640, .height = 1922 },
        .{ .width = 641, .height = 480 },
        .{ .width = 640, .height = 480, .rate_num = 0 },
        .{ .width = 640, .height = 480, .bit_rate = 20_000 },
        .{ .width = 640, .height = 480, .rate_control = .constant, .bit_rate = 26_000_000 },
        .{ .width = 640, .height = 480, .rate_control = .constant_qp, .qp_p = 52 },
        .{ .width = 640, .height = 480, .profile = 88 },
        .{ .width = 640, .height = 480, .profile = 66 },
        .{ .width = 640, .height = 480, .level = 7 },
    };
    for (&refused) |*params| try testing.expectError(error.Unsupported, choose(params));
    // A fixed QP holds no bit rate, so none is checked.
    _ = try choose(&.{ .width = 640, .height = 480, .rate_control = .constant_qp, .bit_rate = 0 });
}

// --- the fake firmware --------------------------------------------------------

const handle_component: u32 = 0x7700;
/// The ports' handles, by their type (PORT_CONTROL, _INPUT, _OUTPUT).
pub const handle_ports = [4]u32{ 0, 0x100, 0x101, 0x102 };
/// The fake's parameter sets: an SPS and a PPS, after start codes.
pub const sps_pps = [_]u8{ 0, 0, 0, 1, 0x67, 0x64, 0, 0x0A, 0xAC, 0xD9, 0x42, 0x8D, 0, 0, 0, 1, 0x68, 0xEB, 0xE3, 0xCB, 0x22, 0xC0 };
/// A key picture's bytes in its two buffers, and another picture's.
pub const key_pieces = [2]u32{ 200, 100 };
pub const other_bytes: u32 = 60;

pub const Param = struct { port: u32, id: u32, size: u32, length: u32, value: [2]u32, inputs: u32 };

const Out = struct {
    flags: u32 = 0,
    pts: i64 = mmal.TIME_UNKNOWN,
    length: u32 = 0,
    in_message: bool = false,
    bytes: [256]u8 = undefined,
};

const BulkOut = struct { length: u32 = 0, bytes: [256]u8 = undefined };

pub const Firmware = struct {
    /// What it answers: the input's encodings, and what it rounds a
    /// picture's pitch up to.
    encodings: [4]u32 = .{ mmal.ENCODING_I420, mmal.ENCODING_NV12, mmal.ENCODING_YV12, mmal.ENCODING_RGB24 },
    encoding_count: u32 = 4,
    pitch_align: u32 = 32,
    /// It keeps the input buffers it was given.
    hold_inputs: bool = false,
    /// It gives input buffers back with their length, their bytes after
    /// them - an empty end's eight - as the firmware may.
    inputs_with_bytes: bool = false,
    /// The picture whose packet it gives back as an event (cmd 0, no
    /// bulk), in place of an output buffer, as the firmware did.
    event_at: ?u32 = null,
    ports: [4]mmal.PortInfo = undefined,
    /// What it was sent.
    create: [@sizeOf(mmal.ComponentCreate)]u8 = undefined,
    create_length: u32 = 0,
    info_set: [2][@sizeOf(mmal.PortInfoSet)]u8 = undefined,
    info_set_length: [2]u32 = @splat(0),
    params: [48]Param = undefined,
    param_count: u32 = 0,
    profile_message: [48]u8 = undefined,
    get_size: u32 = 0,
    first_input: [@sizeOf(mmal.BufferMessage)]u8 = undefined,
    first_input_length: u32 = 0,
    inputs: u32 = 0,
    eos_in: u32 = 0,
    picture: [16384]u8 = undefined,
    picture_length: u32 = 0,
    enabled: [4]bool = @splat(false),
    port_actions: u32 = 0,
    destroyed: bool = false,
    closed: bool = false,
    /// What it holds and sends.
    held: [8]u32 = undefined,
    held_count: u32 = 0,
    replies: [16]mmal.Message = undefined,
    reply_first: u32 = 0,
    reply_count: u32 = 0,
    outs: [8]Out = undefined,
    out_first: u32 = 0,
    out_count: u32 = 0,
    bulks: [8]BulkOut = undefined,
    bulk_first: u32 = 0,
    bulk_count: u32 = 0,
    waiting: mmal.BufferMessage = .{},
    input_waiting: bool = false,
    key_wanted: bool = false,
    pictures: u32 = 0,
    /// What it found wrong.
    errors: u32 = 0,

    fn reset(fw: *Firmware) void {
        fw.* = .{};
        for (&fw.ports, 0..) |*port, port_type| {
            port.* = std.mem.zeroes(mmal.PortInfo);
            port.component_handle = handle_component;
            port.port_type = @intCast(port_type);
            port.port_handle = handle_ports[port_type];
            port.found = 1;
            port.port.buffer_num_min = 1;
            port.port.buffer_num_recommended = 1;
        }
        fw.ports[mmal.PORT_INPUT].format.encoding = mmal.ENCODING_I420;
        fw.ports[mmal.PORT_OUTPUT].format.encoding = mmal.ENCODING_H264;
        fw.ports[mmal.PORT_OUTPUT].port.buffer_size_min = 65536;
        fw.ports[mmal.PORT_OUTPUT].port.buffer_size_recommended = 65536;
    }

    fn reply(fw: *Firmware, request: *const mmal.Header, comptime T: type, answer: T) void {
        var copy = answer;
        copy.h = .{ .type = request.type, .context = request.context };
        fw.push(std.mem.asBytes(&copy));
    }

    fn status(fw: *Firmware, request: *const mmal.Header, value: u32) void {
        fw.reply(request, mmal.StatusReply, .{ .h = undefined, .status = value });
    }

    fn push(fw: *Firmware, bytes: []const u8) void {
        if (fw.reply_count == fw.replies.len) {
            fw.errors += 1;
            return;
        }
        const message = &fw.replies[(fw.reply_first + fw.reply_count) % fw.replies.len];
        @memcpy(message.bytes[0..bytes.len], bytes);
        message.length = @intCast(bytes.len);
        fw.reply_count += 1;
    }

    fn sendMessage(fw: *Firmware, data: [*]const u8, size: u32) void {
        const header: *const mmal.Header = @ptrCast(@alignCast(data));
        if (header.magic != mmal.MAGIC) fw.errors += 1;
        switch (header.type) {
            mmal.MSG_COMPONENT_CREATE => {
                @memcpy(fw.create[0..size], data[0..size]);
                fw.create_length = size;
                fw.reply(header, mmal.ComponentCreateReply, .{ .h = undefined, .status = 0, .component_handle = handle_component, .input_num = 1, .output_num = 1, .clock_num = 0 });
            },
            mmal.MSG_PORT_INFO_GET => {
                const request: *const mmal.PortInfoGet = @ptrCast(@alignCast(data));
                fw.reply(header, mmal.PortInfo, fw.ports[request.port_type]);
            },
            mmal.MSG_PORT_INFO_SET => {
                const request: *const mmal.PortInfoSet = @ptrCast(@alignCast(data));
                const side: usize = if (request.port_type == mmal.PORT_INPUT) 0 else 1;
                @memcpy(fw.info_set[side][0..size], data[0..size]);
                fw.info_set_length[side] = size;
                const port = &fw.ports[request.port_type];
                port.port.buffer_num = request.port.buffer_num;
                port.port.buffer_size = request.port.buffer_size;
                port.format = request.format;
                port.es = request.es;
                if (request.port_type == mmal.PORT_INPUT) {
                    port.es.width = alignUp(port.es.width, fw.pitch_align);
                    port.port.buffer_size_min = port.es.width * port.es.height * 3 / 2;
                }
                fw.status(header, 0);
            },
            mmal.MSG_PORT_ACTION => {
                const request: *const mmal.PortAction = @ptrCast(@alignCast(data));
                const port_type: usize = for (handle_ports, 0..) |port, index| {
                    if (port == request.port_handle) break index;
                } else 0;
                fw.port_actions += 1;
                fw.enabled[port_type] = request.action == mmal.ACTION_ENABLE;
                if (port_type == mmal.PORT_OUTPUT and request.action == mmal.ACTION_DISABLE) fw.giveBackHeld();
                fw.status(header, 0);
            },
            mmal.MSG_PORT_PARAMETER_SET => {
                const request: *const mmal.ParameterSet = @ptrCast(@alignCast(data));
                if (fw.param_count < fw.params.len) {
                    fw.params[fw.param_count] = .{ .port = request.port_handle, .id = request.id, .size = request.size, .length = size, .value = .{ request.value[0], request.value[1] }, .inputs = fw.inputs };
                    fw.param_count += 1;
                }
                if (request.id == mmal.PARAMETER_PROFILE) @memcpy(fw.profile_message[0..], data[0..48]);
                if (request.id == mmal.PARAMETER_VIDEO_REQUEST_I_FRAME) fw.key_wanted = true;
                fw.status(header, 0);
            },
            mmal.MSG_PORT_PARAMETER_GET => {
                const request: *const mmal.ParameterGet = @ptrCast(@alignCast(data));
                fw.get_size = request.size;
                var answer: mmal.ParameterGetReply = .{ .h = undefined, .status = mmal.STATUS_ENOSYS, .id = request.id, .size = 8, .value = @splat(0) };
                if (request.id == mmal.PARAMETER_SUPPORTED_ENCODINGS and request.port_handle == handle_ports[mmal.PORT_INPUT]) {
                    answer.status = 0;
                    answer.size = 8 + 4 * fw.encoding_count;
                    @memcpy(answer.value[0..fw.encoding_count], fw.encodings[0..fw.encoding_count]);
                }
                fw.reply(header, mmal.ParameterGetReply, answer);
            },
            mmal.MSG_COMPONENT_ENABLE, mmal.MSG_COMPONENT_DESTROY => {
                if (header.type == mmal.MSG_COMPONENT_DESTROY) fw.destroyed = true;
                fw.status(header, 0);
            },
            mmal.MSG_COMPONENT_DISABLE => {
                fw.giveBackHeld();
                fw.status(header, 0);
            },
            mmal.MSG_BUFFER_FROM_HOST => {
                const message: *const mmal.BufferMessage = @ptrCast(@alignCast(data));
                if (size != @sizeOf(mmal.BufferMessage)) fw.errors += 1;
                if (message.drvbuf.port_handle == handle_ports[mmal.PORT_INPUT]) {
                    if (fw.first_input_length == 0) {
                        @memcpy(fw.first_input[0..size], data[0..size]);
                        fw.first_input_length = size;
                    }
                    fw.inputs += 1;
                    if (message.buffer.length == 0 and message.buffer.flags & mmal.BUFFER_FLAG_EOS != 0) {
                        fw.eos_in += 1;
                        fw.giveBackInput(message);
                        fw.emit(.{ .flags = mmal.BUFFER_FLAG_EOS });
                    } else {
                        fw.waiting = message.*;
                        fw.input_waiting = true;
                    }
                } else if (message.drvbuf.port_handle == handle_ports[mmal.PORT_OUTPUT]) {
                    if (fw.held_count == fw.held.len) {
                        fw.errors += 1;
                    } else {
                        fw.held[fw.held_count] = message.drvbuf.client_context;
                        fw.held_count += 1;
                    }
                    fw.sendOuts();
                } else fw.errors += 1;
            },
            else => fw.errors += 1,
        }
    }

    fn giveBackInput(fw: *Firmware, message: *const mmal.BufferMessage) void {
        var back = message.*;
        back.h.type = mmal.MSG_BUFFER_TO_HOST;
        if (fw.inputs_with_bytes) {
            const length = if (back.buffer.length == 0) 8 else back.buffer.length;
            fw.pushBulk(length, fw.picture[0..@min(length, fw.picture.len)]);
        } else {
            // As the firmware gives them back: empty, without flags.
            back.buffer.length = 0;
            back.buffer.flags = 0;
        }
        fw.push(std.mem.asBytes(&back));
    }

    /// A bulk of `length` bytes to go out next after those before it, the
    /// first of `bytes` in it.
    fn pushBulk(fw: *Firmware, length: u32, bytes: []const u8) void {
        if (fw.bulk_count == fw.bulks.len) {
            fw.errors += 1;
            return;
        }
        const bulk = &fw.bulks[(fw.bulk_first + fw.bulk_count) % fw.bulks.len];
        bulk.length = length;
        const kept = @min(bytes.len, bulk.bytes.len);
        @memcpy(bulk.bytes[0..kept], bytes[0..kept]);
        fw.bulk_count += 1;
    }

    /// The output buffers it holds, handed back empty, as when its output
    /// or the component is disabled.
    fn giveBackHeld(fw: *Firmware) void {
        for (fw.held[0..fw.held_count]) |context| fw.pushOutput(context, .{});
        fw.held_count = 0;
    }

    /// A picture "encoded" once its bytes came: its input buffer back
    /// (unless it keeps them), then its packets.
    fn encode(fw: *Firmware) void {
        const message = fw.waiting;
        fw.input_waiting = false;
        if (!fw.hold_inputs) fw.giveBackInput(&message);
        const key = fw.pictures == 0 or fw.key_wanted;
        fw.key_wanted = false;
        const number: u8 = @truncate(fw.pictures);
        fw.pictures += 1;
        if (key) {
            var config: Out = .{ .flags = mmal.BUFFER_FLAG_CONFIG | mmal.BUFFER_FLAG_FRAME_END, .length = sps_pps.len, .in_message = true };
            @memcpy(config.bytes[0..sps_pps.len], &sps_pps);
            fw.emit(config);
            var at: u32 = 0;
            for (key_pieces, 0..) |length, piece| {
                var out: Out = .{ .flags = mmal.BUFFER_FLAG_KEYFRAME, .pts = message.buffer.pts, .length = length };
                if (piece == key_pieces.len - 1) out.flags |= mmal.BUFFER_FLAG_FRAME_END;
                for (out.bytes[0..length], 0..) |*byte, offset| byte.* = @truncate(at + offset + number);
                fw.emit(out);
                at += length;
            }
        } else if (fw.event_at == number) {
            var event: mmal.EventToHost = std.mem.zeroes(mmal.EventToHost);
            event.h = .{ .type = mmal.MSG_EVENT_TO_HOST };
            event.port_type = mmal.PORT_OUTPUT;
            event.length = other_bytes;
            fw.push(std.mem.asBytes(&event));
        } else {
            var out: Out = .{ .flags = mmal.BUFFER_FLAG_FRAME_END, .pts = message.buffer.pts, .length = other_bytes };
            for (out.bytes[0..other_bytes], 0..) |*byte, offset| byte.* = @truncate(0x80 + offset + number);
            fw.emit(out);
        }
    }

    fn emit(fw: *Firmware, out: Out) void {
        if (fw.out_count == fw.outs.len) {
            fw.errors += 1;
            return;
        }
        fw.outs[(fw.out_first + fw.out_count) % fw.outs.len] = out;
        fw.out_count += 1;
        fw.sendOuts();
    }

    /// What waits to go out put into the output buffers it holds.
    fn sendOuts(fw: *Firmware) void {
        while (fw.out_count > 0 and fw.held_count > 0) {
            const out = fw.outs[fw.out_first];
            fw.out_first = (fw.out_first + 1) % @as(u32, fw.outs.len);
            fw.out_count -= 1;
            const context = fw.held[0];
            for (1..fw.held_count) |at| fw.held[at - 1] = fw.held[at];
            fw.held_count -= 1;
            fw.pushOutput(context, out);
        }
    }

    fn pushOutput(fw: *Firmware, context: u32, out: Out) void {
        var message: mmal.BufferMessage = .{
            .h = .{ .type = mmal.MSG_BUFFER_TO_HOST },
            .drvbuf = .{ .component_handle = handle_component, .port_handle = handle_ports[mmal.PORT_OUTPUT], .client_context = context },
            .buffer = .{ .data = context, .alloc_size = out_bytes, .length = out.length, .flags = out.flags, .pts = out.pts },
        };
        if (out.in_message) {
            message.payload_in_message = out.length;
            @memcpy(message.short_data[0..out.length], out.bytes[0..out.length]);
        } else if (out.length > 0 or out.flags & mmal.BUFFER_FLAG_EOS != 0) {
            // An empty end of stream's eight bytes come in a bulk too.
            const length = if (out.length == 0) 8 else out.length;
            fw.pushBulk(length, out.bytes[0..length]);
        }
        fw.push(std.mem.asBytes(&message));
    }

    fn queueBulk(fw: *Firmware, bulk: *vchiq.VchiqBulk) u32 {
        const into: [*]u8 = @ptrCast(bulk.data.?);
        if (bulk.direction == vchiq.VCHIQBULK_TRANSMIT) {
            if (!fw.input_waiting or bulk.size != mmal.bulkBytes(fw.waiting.buffer.length)) fw.errors += 1;
            const copied = @min(bulk.size, fw.picture.len);
            @memcpy(fw.picture[0..copied], into[0..copied]);
            fw.picture_length = bulk.size;
            done(bulk);
            fw.encode();
            return vchiq.VCHIQERR_OK;
        }
        if (fw.bulk_count == 0) {
            fw.errors += 1;
            return vchiq.VCHIQERR_SIZE;
        }
        const item = &fw.bulks[fw.bulk_first];
        fw.bulk_first = (fw.bulk_first + 1) % @as(u32, fw.bulks.len);
        fw.bulk_count -= 1;
        if (bulk.size != mmal.bulkBytes(item.length)) fw.errors += 1;
        const copied = @min(item.length, bulk.size, item.bytes.len);
        @memcpy(into[0..copied], item.bytes[0..copied]);
        done(bulk);
        return vchiq.VCHIQERR_OK;
    }

    fn done(bulk: *vchiq.VchiqBulk) void {
        bulk.actual = bulk.size;
        bulk.result = vchiq.VCHIQERR_OK;
        bulk.done.signalled = 1;
    }

    /// The parameter `id` set last on `port`.
    pub fn param(fw: *const Firmware, port: u32, id: u32) ?Param {
        var found: ?Param = null;
        for (fw.params[0..fw.param_count]) |one| {
            if (one.port == port and one.id == id) found = one;
        }
        return found;
    }
};

/// The fake resource's base: a library's header, and the firmware behind
/// it.
const FakeBase = extern struct {
    lib: exec.Library,
    fw: *Firmware,
};

fn fakeOpenService(base: *FakeBase, fourcc: u32, version: u32, version_min: u32, err: ?*u32) callconv(.c) ?*vchiq.VchiqService {
    const fw = base.fw;
    if (fourcc != mmal.SERVICE or version < version_min) fw.errors += 1;
    if (err) |into| into.* = vchiq.VCHIQERR_OK;
    return @ptrCast(fw);
}

fn fakeCloseService(base: *FakeBase, service: ?*vchiq.VchiqService) callconv(.c) void {
    _ = service;
    base.fw.closed = true;
}

fn fakeSendMessage(base: *FakeBase, service: *vchiq.VchiqService, data: [*]const u8, size: u32) callconv(.c) u32 {
    _ = service;
    base.fw.sendMessage(data, size);
    return vchiq.VCHIQERR_OK;
}

fn fakeReceiveMessage(base: *FakeBase, service: *vchiq.VchiqService, buffer: [*]u8, size: u32, length: *u32, timeout_us: u64) callconv(.c) u32 {
    _ = service;
    _ = timeout_us;
    const fw = base.fw;
    if (fw.reply_count == 0) return vchiq.VCHIQERR_TIMEOUT;
    const message = &fw.replies[fw.reply_first];
    fw.reply_first = (fw.reply_first + 1) % @as(u32, fw.replies.len);
    fw.reply_count -= 1;
    const copied = @min(message.length, size);
    @memcpy(buffer[0..copied], message.bytes[0..copied]);
    length.* = message.length;
    return vchiq.VCHIQERR_OK;
}

fn fakeQueueBulk(base: *FakeBase, service: *vchiq.VchiqService, bulk: *vchiq.VchiqBulk) callconv(.c) u32 {
    _ = service;
    return base.fw.queueBulk(bulk);
}

fn fakeWaitBulk(base: *FakeBase, bulk: *vchiq.VchiqBulk, timeout_us: u64) callconv(.c) u32 {
    _ = base;
    _ = timeout_us;
    return if (bulk.done.signalled != 0) bulk.result else vchiq.VCHIQERR_TIMEOUT;
}

const fake_vectors = [_]*const anyopaque{
    exec.vec(fakeOpenService),
    exec.vec(fakeCloseService),
    exec.vec(fakeSendMessage),
    exec.vec(fakeReceiveMessage),
    exec.vec(fakeQueueBulk),
    exec.vec(fakeWaitBulk),
};

comptime {
    const interface = sdk.interface.vchiq;
    if (!exec.libraries.sameSignature(@TypeOf(&fakeOpenService), interface.Fn.OpenService) or
        !exec.libraries.sameSignature(@TypeOf(&fakeCloseService), interface.Fn.CloseService) or
        !exec.libraries.sameSignature(@TypeOf(&fakeSendMessage), interface.Fn.SendMessage) or
        !exec.libraries.sameSignature(@TypeOf(&fakeReceiveMessage), interface.Fn.ReceiveMessage) or
        !exec.libraries.sameSignature(@TypeOf(&fakeQueueBulk), interface.Fn.QueueBulk) or
        !exec.libraries.sameSignature(@TypeOf(&fakeWaitBulk), interface.Fn.WaitBulk))
        @compileError("the fake's functions are not vchiq.resource's");
    if (interface.LVO.WaitBulk != exec.libraries.lvo(fake_vectors.len - 1)) @compileError("the fake's table is not vchiq.resource's");
}

pub const Rig = struct {
    vb: *VideoBase,
    fake: ?*exec.Library,

    /// exec, the resource and - unless `with_fake` is false - `fw` behind a
    /// vchiq.resource of its own.
    pub fn up(fw: *Firmware, with_fake: bool) !Rig {
        try kexec.setUp();
        fw.reset();
        const made = kexec.InitResident(kexec.SysBase, &video_init.video_resource_tag, null) orelse return error.NoResource;
        const vb: *VideoBase = @fieldParentPtr("lib", @as(*exec.Library, @ptrCast(@alignCast(made))));
        var fake: ?*exec.Library = null;
        if (with_fake) {
            const lib = kexec.MakeLibrary(kexec.SysBase, &fake_vectors, @sizeOf(FakeBase), null, null) orelse return error.NoMemory;
            const base: *FakeBase = @fieldParentPtr("lib", lib);
            base.fw = fw;
            lib.node.name = vchiq.VCHIQNAME;
            lib.node.type = .resource;
            kexec.AddResource(kexec.SysBase, lib);
            fake = lib;
        }
        return .{ .vb = vb, .fake = fake };
    }

    pub fn down(rig: *Rig) !void {
        if (rig.fake) |lib| {
            kexec.RemResource(kexec.SysBase, lib);
            kexec.freeLibraryMemory(kexec.SysBase, lib);
        }
        kexec.RemResource(kexec.SysBase, @ptrCast(&rig.vb.lib));
        kexec.freeLibraryMemory(kexec.SysBase, &rig.vb.lib);
        try kexec.expectNoLeaks();
    }
};

fn word(bytes: []const u8, at: usize) u32 {
    return std.mem.readInt(u32, bytes[at..][0..4], .little);
}

/// A 40 x 36 picture in NV12, its rows 48 bytes apart: each sample its own
/// value, from where it is.
pub const Source = struct {
    luma: [36 * 48]u8,
    chroma: [18 * 48]u8,

    pub fn make() Source {
        var source: Source = undefined;
        for (0..36) |row| for (0..48) |column| {
            source.luma[row * 48 + column] = @truncate(row * 7 + column);
        };
        for (0..18) |row| for (0..48) |column| {
            source.chroma[row * 48 + column] = @truncate(0x40 + row * 5 + column);
        };
        return source;
    }

    fn picture(source: *const Source, time: u64, kind: Kind) Picture {
        return .{ .planes = .{ &source.luma, &source.chroma, null }, .pitches = .{ 48, 48, 0 }, .time = time, .kind = kind };
    }
};

const small: Params = .{ .width = 40, .height = 36, .rate_num = 25, .rate_den = 1, .bit_rate = 2_000_000, .gop = 30 };

test "open and feed: the messages to the firmware, laid out as MMAL has them" {
    var fw: Firmware = undefined;
    var rig = try Rig.up(&fw, true);
    defer kexec.deinit();
    const session = try open(rig.vb, &small);

    // COMPONENT_CREATE (mmal-msg.h:83 the header, 104 the request): the
    // header's magic and type, then client_component, the name in 128
    // bytes, pid; 160 bytes.
    try testing.expectEqual(@as(u32, 24 + 136), fw.create_length);
    try testing.expectEqual(mmal.MAGIC, word(&fw.create, 0));
    try testing.expectEqual(mmal.MSG_COMPONENT_CREATE, word(&fw.create, 4));
    try testing.expectEqual(@as(u32, 0), word(&fw.create, 24));
    try testing.expectEqualStrings("ril.video_encode\x00", fw.create[28..45]);
    try testing.expectEqual(@as(u32, 0), word(&fw.create, 156));

    // The input's list of formats asked for, as much as a reply holds.
    try testing.expectEqual(@as(u32, 8 + most_encodings * 4), fw.get_size);

    // PORT_INFO_SET (mmal-msg.h:170): the handles at 24-35, the port at 36
    // (mmal-msg-port.h:47-109: buffer_num at +44, buffer_size at +48),
    // the format at 100 (mmal-msg-format.h:67: encoding +4, bitrate +16),
    // the video format at 132 (mmal-msg-format.h:31), the extra data at
    // 176; 304 bytes.
    const in = &fw.info_set[0];
    try testing.expectEqual(@as(u32, 24 + 280), fw.info_set_length[0]);
    try testing.expectEqual(mmal.MSG_PORT_INFO_SET, word(in, 4));
    try testing.expectEqual(handle_component, word(in, 24));
    try testing.expectEqual(mmal.PORT_INPUT, word(in, 28));
    try testing.expectEqual(@as(u32, 0), word(in, 32));
    try testing.expectEqual(@as(u32, in_least), word(in, 36 + 44));
    try testing.expectEqual(@as(u32, 64 * 48 * 3 / 2), word(in, 36 + 48));
    try testing.expectEqual(mmal.ES_TYPE_VIDEO, word(in, 100));
    try testing.expectEqual(mmal.ENCODING_NV12, word(in, 104));
    try testing.expectEqual(@as(u32, 0), word(in, 108));
    try testing.expectEqual(@as(u32, 0), word(in, 116));
    // width, height, crop x y w h, frame rate, aspect, colour space.
    const in_video = [_]u32{ 64, 48, 0, 0, 40, 36, 25, 1, 1, 1, 0 };
    for (in_video, 0..) |value, field| try testing.expectEqual(value, word(in, 132 + 4 * field));

    const out = &fw.info_set[1];
    try testing.expectEqual(@as(u32, 24 + 280), fw.info_set_length[1]);
    try testing.expectEqual(mmal.PORT_OUTPUT, word(out, 28));
    try testing.expectEqual(@as(u32, out_least), word(out, 36 + 44));
    try testing.expectEqual(out_bytes, word(out, 36 + 48));
    try testing.expectEqual(mmal.ENCODING_H264, word(out, 104));
    try testing.expectEqual(@as(u32, 2_000_000), word(out, 116));
    const out_video = [_]u32{ 40, 48, 0, 0, 40, 36, 25, 1, 1, 1, 0 };
    for (out_video, 0..) |value, field| try testing.expectEqual(value, word(out, 132 + 4 * field));

    // PORT_PARAMETER_SET (mmal-msg.h:335): the handles, the id, the size -
    // the value's bytes and the id's and size's eight - then the value,
    // sent as far as it goes. High at level 2: 3 x 3 macroblocks 25 times
    // a second, at 2 Mbit/s, past what 1.3 allows.
    const profile = &fw.profile_message;
    try testing.expectEqual(mmal.MSG_PORT_PARAMETER_SET, word(profile, 4));
    try testing.expectEqual(handle_component, word(profile, 24));
    try testing.expectEqual(handle_ports[mmal.PORT_OUTPUT], word(profile, 28));
    try testing.expectEqual(mmal.PARAMETER_PROFILE, word(profile, 32));
    try testing.expectEqual(@as(u32, 16), word(profile, 36));
    try testing.expectEqual(mmal.VIDEO_PROFILE_H264_HIGH, word(profile, 40));
    try testing.expectEqual(mmal.VIDEO_LEVEL_H264_2, word(profile, 44));
    try testing.expectEqual(@as(u32, 48), fw.param(handle_ports[mmal.PORT_OUTPUT], mmal.PARAMETER_PROFILE).?.length);

    const output = handle_ports[mmal.PORT_OUTPUT];
    const control = handle_ports[mmal.PORT_CONTROL];
    const expected = [_]struct { port: u32, id: u32, value: u32 }{
        .{ .port = control, .id = mmal.PARAMETER_MINIMISE_FRAGMENTATION, .value = 1 },
        .{ .port = control, .id = mmal.PARAMETER_VIDEO_ENCODE_HEADERS_WITH_FRAME, .value = 0 },
        .{ .port = control, .id = mmal.PARAMETER_VIDEO_ENCODE_HEADER_ON_OPEN, .value = 0 },
        .{ .port = output, .id = mmal.PARAMETER_INTRAPERIOD, .value = 30 },
        .{ .port = output, .id = mmal.PARAMETER_RATECONTROL, .value = mmal.VIDEO_RATECONTROL_VARIABLE },
        .{ .port = output, .id = mmal.PARAMETER_VIDEO_BIT_RATE, .value = 2_000_000 },
        .{ .port = output, .id = mmal.PARAMETER_NALUNITFORMAT, .value = mmal.VIDEO_NALUNITFORMAT_STARTCODES },
        .{ .port = output, .id = mmal.PARAMETER_VIDEO_ENCODE_INLINE_HEADER, .value = 1 },
        .{ .port = output, .id = mmal.PARAMETER_VIDEO_ENCODE_SPS_TIMING, .value = 1 },
    };
    for (expected) |one| {
        const sent = fw.param(one.port, one.id) orelse return error.NotSent;
        try testing.expectEqual(one.value, sent.value[0]);
        try testing.expectEqual(@as(u32, 12), sent.size);
        try testing.expectEqual(@as(u32, 44), sent.length);
    }
    const rate = fw.param(output, mmal.PARAMETER_VIDEO_FRAME_RATE).?;
    try testing.expectEqual(@as(u32, 16), rate.size);
    try testing.expectEqual([2]u32{ 25, 1 }, rate.value);
    // A bit rate held: the quantisers the firmware's own, none to start
    // from, and CABAC as the firmware has it.
    try testing.expectEqual(@as(?Param, null), fw.param(output, mmal.PARAMETER_VIDEO_ENCODE_MIN_QUANT));
    try testing.expectEqual(@as(?Param, null), fw.param(output, mmal.PARAMETER_VIDEO_ENCODE_MAX_QUANT));
    try testing.expectEqual(@as(?Param, null), fw.param(output, mmal.PARAMETER_VIDEO_ENCODE_INITIAL_QUANT));
    try testing.expectEqual(@as(?Param, null), fw.param(output, mmal.PARAMETER_VIDEO_ENCODE_H264_DISABLE_CABAC));

    // Enabled, the output's buffers handed over.
    try testing.expect(fw.enabled[mmal.PORT_INPUT] and fw.enabled[mmal.PORT_OUTPUT]);
    try testing.expectEqual(@as(u32, out_least), fw.held_count);

    // BUFFER_FROM_HOST (mmal-msg.h:309): the driver's part at 24
    // (mmal-msg.h:275), the buffer's header at 56 (mmal-msg.h:283: cmd +8,
    // length +20, flags +28, pts +32, dts +40), payload_in_message at
    // 160; 296 bytes, its 64-bit times on 8-byte boundaries.
    const source = Source.make();
    try feed(session, &source.picture(0x1_0000_0001, .auto));
    const message = &fw.first_input;
    try testing.expectEqual(@as(u32, 296), fw.first_input_length);
    try testing.expectEqual(mmal.MSG_BUFFER_FROM_HOST, word(message, 4));
    try testing.expectEqual(mmal.MAGIC, word(message, 24));
    try testing.expectEqual(handle_component, word(message, 28));
    try testing.expectEqual(handle_ports[mmal.PORT_INPUT], word(message, 32));
    try testing.expectEqual(@as(u32, 1), word(message, 36));
    try testing.expectEqual(@as(u32, 0), word(message, 56 + 8));
    try testing.expectEqual(@as(u32, 64 * 48 * 3 / 2), word(message, 56 + 20));
    try testing.expectEqual(mmal.BUFFER_FLAG_FRAME_END, word(message, 56 + 28));
    try testing.expectEqual(@as(u32, 1), word(message, 56 + 32));
    try testing.expectEqual(@as(u32, 1), word(message, 56 + 36));
    try testing.expectEqual(@as(u32, 0), word(message, 56 + 40));
    try testing.expectEqual(@as(u32, 0x8000_0000), word(message, 56 + 44));
    try testing.expectEqual(@as(u32, 0), word(message, 160));
    try testing.expectEqual(mmal.bulkBytes(64 * 48 * 3 / 2), fw.picture_length);

    close(session);
    try testing.expect(fw.destroyed and fw.closed);
    try testing.expectEqual(@as(u32, 0), fw.errors);
    try rig.down();
}

test "a stream: parameter sets, a key picture in two buffers, a picture after it, a key picture asked for, the end, and on again" {
    var fw: Firmware = undefined;
    var rig = try Rig.up(&fw, true);
    defer kexec.deinit();
    const session = try open(rig.vb, &small);
    const source = Source.make();

    try feed(session, &source.picture(1_000, .auto));
    try feed(session, &source.picture(41_000, .auto));
    var packet: Packet = .{};
    // The parameter sets as the firmware wrote them, with the time of the
    // picture they come before.
    try testing.expect(try receive(session, &packet));
    try testing.expect(packet.config and !packet.key);
    try testing.expectEqualSlices(u8, &sps_pps, packet.data.?[0..packet.bytes]);
    try testing.expectEqual(@as(u64, 1_000), packet.time);
    release(session, &packet);
    try testing.expectEqual(@as(u32, 0), packet.slot);
    // The key picture, its two buffers' bytes joined.
    try testing.expect(try receive(session, &packet));
    try testing.expect(packet.key and !packet.config);
    try testing.expectEqual(key_pieces[0] + key_pieces[1], packet.bytes);
    for (packet.data.?[0..packet.bytes], 0..) |byte, offset| try testing.expectEqual(@as(u8, @truncate(offset)), byte);
    try testing.expectEqual(@as(u64, 1_000), packet.time);
    var kept = packet;
    // The picture after it, while the key picture is still lent.
    var second: Packet = .{};
    try testing.expect(try receive(session, &second));
    try testing.expect(!second.key and !second.config);
    try testing.expectEqual(other_bytes, second.bytes);
    try testing.expectEqual(@as(u8, 0x81), second.data.?[0]);
    try testing.expectEqual(@as(u64, 41_000), second.time);
    try testing.expect(kept.data.? != second.data.?);
    release(session, &kept);
    release(session, &second);
    // Nothing more until more is fed.
    try testing.expect(!try receive(session, &packet));

    // A key picture asked for: the firmware is asked before the picture
    // goes, and writes the parameter sets again.
    try feed(session, &source.picture(81_000, .key));
    const asked = fw.param(handle_ports[mmal.PORT_OUTPUT], mmal.PARAMETER_VIDEO_REQUEST_I_FRAME).?;
    try testing.expectEqual(@as(u32, 2), asked.inputs);
    try testing.expectEqual(@as(u32, 1), asked.value[0]);
    try testing.expect(try receive(session, &packet));
    try testing.expect(packet.config);
    try testing.expectEqual(@as(u64, 81_000), packet.time);
    release(session, &packet);
    try testing.expect(try receive(session, &packet));
    try testing.expect(packet.key);
    try testing.expectEqual(@as(u64, 81_000), packet.time);
    release(session, &packet);

    // The end: the empty buffer goes in, the output's end comes out.
    try flush(session);
    try testing.expectEqual(@as(u32, 1), fw.eos_in);
    try testing.expect(!try receive(session, &packet));
    try testing.expect(!try receive(session, &packet));

    // A picture after the end starts the ports over, and is a key picture
    // with the parameter sets before it.
    const actions = fw.port_actions;
    try feed(session, &source.picture(121_000, .auto));
    try testing.expectEqual(actions + 4, fw.port_actions);
    try testing.expect(fw.enabled[mmal.PORT_INPUT] and fw.enabled[mmal.PORT_OUTPUT]);
    try testing.expect(try receive(session, &packet));
    try testing.expect(packet.config);
    try testing.expectEqual(@as(u64, 121_000), packet.time);
    release(session, &packet);
    try testing.expect(try receive(session, &packet));
    try testing.expect(packet.key);
    try testing.expectEqual(@as(u64, 121_000), packet.time);
    release(session, &packet);

    var said: Info = .{};
    info(session, &said);
    try testing.expectEqual(@as(u32, 100), said.profile);
    try testing.expectEqual(@as(u32, 20), said.level);
    try testing.expectEqual(@as(u32, 48), said.coded_width);
    try testing.expectEqual(@as(u32, 48), said.coded_height);
    try testing.expectEqual(@as(u32, 64), said.pitch);
    try testing.expectEqual(@as(u32, 48), said.rows);
    try testing.expectEqual(Format.nv12, said.firmware_format);
    try testing.expectEqual(Format.nv12.bit() | Format.i420.bit() | Format.rgb24.bit(), said.formats);
    try testing.expect(said.own_headers and said.headers_repeated);
    try testing.expectEqual(@as(u32, 9 * 400 + 4096), said.largest_packet);

    close(session);
    try testing.expectEqual(@as(u32, 0), fw.errors);
    try rig.down();
}

test "the picture in the firmware's layout: NV12 as it is, its edges repeated to whole macroblocks" {
    var fw: Firmware = undefined;
    var rig = try Rig.up(&fw, true);
    defer kexec.deinit();
    const session = try open(rig.vb, &small);
    const source = Source.make();
    try feed(session, &source.picture(0, .auto));
    const into = &fw.picture;
    for (0..48) |row| for (0..48) |column| {
        const from = @as(usize, @min(row, 35)) * 48 + @min(column, 39);
        try testing.expectEqual(source.luma[from], into[row * 64 + column]);
    };
    for (0..24) |row| for (0..24) |pair| for (0..2) |half| {
        const from = @as(usize, @min(row, 17)) * 48 + @as(usize, @min(pair, 19)) * 2 + half;
        try testing.expectEqual(source.chroma[from], into[64 * 48 + row * 64 + pair * 2 + half]);
    };
    close(session);
    try testing.expectEqual(@as(u32, 0), fw.errors);
    try rig.down();
}

test "a firmware that takes I420 alone: NV12 parted into its planes, the pitch as the firmware rounds it" {
    var fw: Firmware = undefined;
    var rig = try Rig.up(&fw, true);
    defer kexec.deinit();
    fw.encodings[0] = mmal.ENCODING_I420;
    fw.encoding_count = 1;
    fw.pitch_align = 128;
    const session = try open(rig.vb, &small);
    var said: Info = .{};
    info(session, &said);
    try testing.expectEqual(Format.i420, said.firmware_format);
    try testing.expectEqual(@as(u32, 128), said.pitch);
    try testing.expectEqual(mmal.ENCODING_I420, word(&fw.info_set[0], 104));
    // The buffers set again for the firmware's pitch.
    try testing.expectEqual(@as(u32, 128 * 48 * 3 / 2), word(&fw.info_set[0], 36 + 48));
    try testing.expectEqual(@as(u32, 128), word(&fw.info_set[0], 132));
    const source = Source.make();
    try feed(session, &source.picture(0, .auto));
    const into = &fw.picture;
    try testing.expectEqual(source.luma[35 * 48 + 39], into[47 * 128 + 47]);
    const cb = 128 * 48;
    const cr = cb + 64 * 24;
    for (0..24) |row| for (0..24) |column| {
        const from = @as(usize, @min(row, 17)) * 48 + @as(usize, @min(column, 19)) * 2;
        try testing.expectEqual(source.chroma[from], into[cb + row * 64 + column]);
        try testing.expectEqual(source.chroma[from + 1], into[cr + row * 64 + column]);
    };
    close(session);
    // An RGB format the firmware does not list is refused, and nothing is
    // kept.
    var bgra = small;
    bgra.format = .bgra32;
    try testing.expectError(error.Unsupported, open(rig.vb, &bgra));
    try testing.expectEqual(@as(u32, 0), fw.errors);
    try rig.down();
}

test "a fixed QP: the QPs set, no bit rate, CABAC at the fastest preset too" {
    var fw: Firmware = undefined;
    var rig = try Rig.up(&fw, true);
    defer kexec.deinit();
    var params = small;
    params.rate_control = .constant_qp;
    params.qp_i = 22;
    params.qp_p = 25;
    params.preset = 0;
    params.profile = 77;
    const session = try open(rig.vb, &params);
    const output = handle_ports[mmal.PORT_OUTPUT];
    try testing.expectEqual(@as(u32, 0), word(&fw.info_set[1], 116));
    try testing.expectEqual(@as(u32, 22), fw.param(output, mmal.PARAMETER_VIDEO_ENCODE_INITIAL_QUANT).?.value[0]);
    try testing.expectEqual(@as(u32, 22), fw.param(output, mmal.PARAMETER_VIDEO_ENCODE_MIN_QUANT).?.value[0]);
    try testing.expectEqual(@as(u32, 25), fw.param(output, mmal.PARAMETER_VIDEO_ENCODE_MAX_QUANT).?.value[0]);
    try testing.expectEqual(@as(u32, 25), fw.param(output, mmal.PARAMETER_VIDEO_ENCODE_QP_P).?.value[0]);
    try testing.expectEqual(@as(?Param, null), fw.param(output, mmal.PARAMETER_RATECONTROL));
    try testing.expectEqual(@as(?Param, null), fw.param(output, mmal.PARAMETER_VIDEO_BIT_RATE));
    try testing.expectEqual(@as(?Param, null), fw.param(output, mmal.PARAMETER_VIDEO_ENCODE_H264_DISABLE_CABAC));
    try testing.expectEqual(mmal.VIDEO_PROFILE_H264_MAIN, word(&fw.profile_message, 40));
    close(session);
    try testing.expectEqual(@as(u32, 0), fw.errors);
    try rig.down();
}

test "full: every input buffer with the firmware and a packet waiting" {
    var fw: Firmware = undefined;
    var rig = try Rig.up(&fw, true);
    defer kexec.deinit();
    fw.hold_inputs = true;
    const session = try open(rig.vb, &small);
    const source = Source.make();
    for (0..in_least) |number| try feed(session, &source.picture(number * 40_000, .auto));
    try testing.expectError(error.Full, feed(session, &source.picture(200_000, .auto)));
    var packet: Packet = .{};
    try testing.expect(try receive(session, &packet));
    try testing.expect(packet.config);
    release(session, &packet);
    // A picture without its colour is not taken.
    try testing.expectError(error.Unsupported, feed(session, &.{ .planes = .{ &source.luma, null, null }, .pitches = .{ 48, 48, 0 } }));
    close(session);
    try testing.expectEqual(@as(u32, 0), fw.errors);
    try rig.down();
}

test "the end while every packet is lent: its bytes taken after the packets' before it, in the order they came" {
    var fw: Firmware = undefined;
    var rig = try Rig.up(&fw, true);
    defer kexec.deinit();
    // Room in the firmware for the parameter sets, the key picture's two
    // buffers and the end at once.
    fw.ports[mmal.PORT_OUTPUT].port.buffer_num_recommended = 4;
    const session = try open(rig.vb, &small);
    const source = Source.make();
    for (&session.slots) |*slot| slot.state = .lent;
    try feed(session, &source.picture(1_000, .auto));
    try flush(session);
    var packet: Packet = .{};
    try testing.expectError(error.Full, receive(session, &packet));
    try testing.expectEqual(@as(u32, 4), session.pending_count);
    try testing.expectEqual(@as(u32, 0), fw.errors);
    for (&session.slots) |*slot| slot.state = .free;
    try testing.expect(try receive(session, &packet));
    try testing.expect(packet.config);
    release(session, &packet);
    try testing.expect(try receive(session, &packet));
    try testing.expect(packet.key);
    try testing.expectEqual(key_pieces[0] + key_pieces[1], packet.bytes);
    for (packet.data.?[0..packet.bytes], 0..) |byte, offset| try testing.expectEqual(@as(u8, @truncate(offset)), byte);
    release(session, &packet);
    try testing.expect(!try receive(session, &packet));
    try testing.expect(session.ended);
    close(session);
    try testing.expectEqual(@as(u32, 0), fw.errors);
    try rig.down();
}

test "input buffers given back with their bytes: taken into their own blocks, before the packets after them" {
    var fw: Firmware = undefined;
    var rig = try Rig.up(&fw, true);
    defer kexec.deinit();
    fw.inputs_with_bytes = true;
    const session = try open(rig.vb, &small);
    const source = Source.make();
    var packet: Packet = .{};
    for (0..3) |number| {
        try feed(session, &source.picture(number * 40_000, .auto));
        while (try receive(session, &packet)) release(session, &packet);
    }
    try testing.expectEqual(@as(u32, 3), fw.pictures);
    try flush(session);
    while (try receive(session, &packet)) release(session, &packet);
    try testing.expect(session.ended);
    for (session.in_slots[0..session.in_count]) |*slot| try testing.expect(!slot.with_vpu);
    close(session);
    try testing.expectEqual(@as(u32, 0), fw.errors);
    try rig.down();
}

test "output buffers numbered from 1; a packet given back as an event fails the stream" {
    var fw: Firmware = undefined;
    var rig = try Rig.up(&fw, true);
    defer kexec.deinit();
    fw.event_at = 2;
    const session = try open(rig.vb, &small);
    try testing.expect(fw.held_count > 0);
    for (fw.held[0..fw.held_count]) |context| try testing.expect(context & 0xFF != 0);
    const source = Source.make();
    var packet: Packet = .{};
    var failed: ?Error = null;
    for (0..4) |number| {
        feed(session, &source.picture(number * 40_000, .auto)) catch |why| {
            failed = why;
            break;
        };
        while (receive(session, &packet) catch |why| {
            failed = why;
            break;
        }) release(session, &packet);
        if (failed != null) break;
    }
    try testing.expectEqual(@as(?Error, error.Failed), failed);
    try testing.expectEqual(@as(u32, 3), fw.pictures);
    close(session);
    try testing.expectEqual(@as(u32, 0), fw.errors);
    try rig.down();
}

test "without vchiq.resource there is no engine, and nothing is kept" {
    var fw: Firmware = undefined;
    var rig = try Rig.up(&fw, false);
    defer kexec.deinit();
    try testing.expectError(error.NoEngine, open(rig.vb, &small));
    try rig.down();
}
