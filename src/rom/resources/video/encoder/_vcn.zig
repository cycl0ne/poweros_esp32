// SPDX-License-Identifier: MPL-2.0
//! The encoder on an AMD graphics device: video block 4.0.2's, H.264,
//! H.265 and AV1 on the decoder's unified queue (`codec/_vcn.zig`), its
//! indirect buffers written by `codec/_vcnenc.zig`. A session of the
//! firmware's encoder for each encoder opened.
//!
//! **Opening** wakes the video block as a decoder's first open does
//! (`startVcn`, which reads the firmware and notes its version), checks
//! that the firmware's encoder speaks interface 1.1 or later, takes the
//! session's memory on the device and begins the session: its size, its
//! rate control, its latency - one indirect buffer, waited for. An AV1
//! session's memory holds the default CDF table too, copied in once.
//!
//! **The limits** are each codec's most size as far as the device's
//! memory holds a session of it: `deviceBytes` counts every piece
//! `allocate` takes, and where the largest piece of the device's memory
//! free (amdgpu.resource's AvailGPUMemory) does not hold a session of
//! the most size in every format asked about, the most size is shrunk,
//! width and height in proportion, until it does (`limitsIn`). AV1 at
//! 8192 x 4352 takes 307 MiB from NV12 and 511 from P010, of the 384
//! MiB the resource hands out of a Radeon 780M's 512.
//!
//! **Two places for a picture** (`slot_count`), each its own memory on
//! the device: the picture's planes, as the firmware reads them -
//! linear, NV12, P010 or 32-bit RGB, the rows 256 bytes apart - the bytes it
//! writes, and a control piece that holds the picture's indirect buffer
//! and the firmware's feedback. A picture fed is copied into the next
//! place in turn, its buffer written there and run; the place is free
//! again once its packet was received. While one picture is coded the
//! next can be copied in.
//!
//! **The size coded** is larger than the picture where its width is not
//! a multiple of the codec's block across or its height down: the
//! picture is copied at the size coded, each row's last pixel repeated
//! out to the coded width and its last row down to the coded height, so
//! what the chip codes past the picture's edge is the edge continued -
//! what a player shows that shows the whole frame. Only the repeated
//! pixels are written past what is copied: a row's end goes through a
//! small buffer with them. The firmware is told of no padding of its own
//! (`codec/_vcnenc.zig`), which it would fill with black, but for the two
//! rows past a height that is a multiple of 8 alone, which AV1 is coded
//! with by the firmware's workaround.
//!
//! **The reconstructed pictures** are two, in the session's context
//! buffer: the last reference picture and the one being coded, which
//! takes the other's place. A P picture refers to the last picture that
//! is a reference; an IDR picture starts over.
//!
//! **A packet** is made when its picture's fence has passed: the units
//! fed with the picture, then the bytes the firmware wrote - as many as
//! its feedback says - read from the device by streaming loads into one
//! of four buffers of the system's memory (`packet_count`), lent until
//! released.
//!
//! **The headers** are the caller's: the slice header comes as bits
//! with the places of the fields the firmware fills in - H.264's
//! first_mb_in_slice and slice_qp_delta, H.265's first slice flag,
//! segment address, SAO flags, slice_qp_delta and loop filter across
//! slices -; the template it copies the rest from is made here. The
//! firmware adds the start code and the emulation prevention. AV1's
//! frame comes as its OBU's header byte and its uncompressed header,
//! with the places of the parts the firmware writes, and the OBU's
//! instructions are made here; the firmware writes the OBU's size and
//! its tile group.
//!
//! **H.265** is coded as the firmware's own features allow, by the minor
//! of its encoder: sample adaptive offsets but at VEPRESET_SPEED, whose
//! mode the firmware runs only without them; asymmetric partitions and
//! strong intra smoothing; transform skipping from minor 2; a QP for
//! each coding unit where a rate is kept to, which the rate control
//! steers by; dependent slice segments in the picture parameter set
//! before minor 23, whose slice segment instruction takes the flag with
//! the address. Main from 8-bit pictures, Main 10 from P010.
//!
//! **AV1** is Main (seq_profile 0), 8-bit or 10-bit from P010: one frame
//! OBU a picture, a key frame or an inter frame referring to the frame
//! before it, which starts from that frame's CDFs - or from the default
//! table where it is error resilient - at a base_q_idx from 8 to 255.
//! It is coded 64 columns at a time across and 16 rows down, but two
//! rows more where the height is a multiple of 8 alone, in one tile
//! column up to 4096 across and two past it, with as many tile rows as
//! keep a tile within 4096 x 2304 samples.

const sdk = @import("sdk");
const exec = sdk.exec;
const amdgpu = sdk.resources.amdgpu;
const types = sdk.resources.video;
const ExecBase = sdk.interface.exec.ExecBase;
const base = @import("../video_base.zig");
const VideoBase = base.VideoBase;
const vcn = @import("../codec/_vcn.zig");
const enc = @import("../codec/_vcnenc.zig");
const av1_cdf = @import("../codec/_av1cdf.zig");
const encoding = @import("_encoder.zig");
const opening = @import("../decoder/openvideodecoder.zig");

/// Places for a picture on the device, and packet buffers in the
/// system's memory.
const slot_count = 2;
const packet_count = 4;
/// A place's control piece: the indirect buffer, then the feedback.
const control_bytes: u32 = 8192;
const feedback_at: u32 = 4096;
/// How long a buffer the firmware was handed is waited for.
const answer_us: u64 = 1_000_000;
/// How often a fence is looked at while waiting.
const look_us: u32 = 200;
/// The least room for a picture's bytes.
const least_bitstream: u32 = 256 * 1024;

/// What the encoder takes, where the device's memory holds it: H.264
/// from 128 x 128 to 4096 x 2304, coded in whole macroblocks; H.265 from
/// 130 x 128, 64 columns at a time across and 16 rows down, from P010
/// too; AV1 likewise from 128 x 128 to 8192 x 4352.
const h264_limits: types.VideoEncLimits = .{
    .least_width = 128,
    .least_height = 128,
    .most_width = 4096,
    .most_height = 2304,
    .align_width = 16,
    .align_height = 16,
    .formats = 1 << types.VEFMT_NV12 | 1 << types.VEFMT_I420 | 1 << types.VEFMT_BGRA32 | 1 << types.VEFMT_RGBA32,
};
const h265_limits: types.VideoEncLimits = .{
    .least_width = 130,
    .least_height = 128,
    .most_width = 4096,
    .most_height = 2304,
    .align_width = 64,
    .align_height = 16,
    .formats = h264_limits.formats | 1 << types.VEFMT_P010,
};
const av1_limits: types.VideoEncLimits = .{
    .least_width = 128,
    .least_height = 128,
    .most_width = 8192,
    .most_height = 4352,
    .align_width = 64,
    .align_height = 16,
    .formats = h265_limits.formats,
};

/// The codecs the encoder takes.
const offered = types.VDCODEC_H264 | types.VDCODEC_H265 | types.VDCODEC_AV1;

/// amdgpu.resource's first revision that says what of the device's
/// memory is free.
const avail_revision = 28;

/// The quantisers of I and P pictures without any asked for; AV1's
/// qindexes, whose steps are about those of QP 22 and 24.
const default_qp_i: u32 = 22;
const default_qp_p: u32 = 24;
const default_qindex_i: u32 = 56;
const default_qindex_p: u32 = 73;

/// A place for a picture.
const Slot = struct {
    control: amdgpu.GPUMemory = .{},
    input: amdgpu.GPUMemory = .{},
    bitstream: amdgpu.GPUMemory = .{},
    /// Holds a picture whose packet was not received, the fence it is
    /// done at, its time, whether it is a key picture, its number.
    busy: bool = false,
    sequence: u32 = 0,
    time: u64 = 0,
    key: bool = false,
    number: u32 = 0,
    /// The units fed with it, in the system's memory.
    units: ?[*]u8 = null,
    units_room: u32 = 0,
    unit_bytes: u32 = 0,
};

/// A packet's buffer.
const Packet = struct {
    memory: ?[*]u8 = null,
    room: u32 = 0,
    lent: bool = false,
};

/// An encoder: one session of the firmware's.
pub const Vcn = struct {
    vb: *VideoBase,
    params: types.VideoEncParams,
    setup: enc.Setup,
    encoder_info: types.VideoEncInfo,
    /// The session's own buffer, its context buffer, and AV1's default
    /// CDF table.
    session: amdgpu.GPUMemory = .{},
    context: amdgpu.GPUMemory = .{},
    cdf: amdgpu.GPUMemory = .{},
    slots: [slot_count]Slot = @splat(.{}),
    packets: [packet_count]Packet = @splat(.{}),
    /// A picture's input: the rows `pitch` bytes apart, the colour plane
    /// `chroma_at` bytes in, `input_bytes` in all; the room for its
    /// bytes.
    pitch: u32 = 0,
    chroma_at: u32 = 0,
    input_bytes: u32 = 0,
    bitstream_bytes: u32 = 0,
    /// The pictures fed and received, from the first; the firmware's
    /// tasks numbered; the last fence handed out.
    fed: u32 = 0,
    received: u32 = 0,
    task: u32 = 0,
    last: u32 = 0,
    submitted: bool = false,
    /// Whether the session was begun, whether every picture is to come
    /// out, and VDERR_OK or the error the stream stopped on.
    begun: bool = false,
    flushing: bool = false,
    failed: u32 = types.VDERR_OK,
    /// The last reference picture: its place in the context buffer
    /// (NO_PICTURE for none), its kind and order count; the pictures
    /// since the last IDR picture.
    ref_index: u32 = enc.NO_PICTURE,
    ref_kind: u32 = 0,
    ref_poc: u32 = 0,
    since_key: u32 = 0,
    /// The quantisers the firmware holds.
    quantisers: enc.Quantisers = .{ .i = 0, .p = 0 },
    /// An I420 picture's colour row, interleaved on its way, as wide as
    /// the size coded.
    row: ?[*]u8 = null,
    row_bytes: u32 = 0,
    /// The indirect buffer being written.
    ib: [enc.most_words]u32 = undefined,

    // --- the backend's functions ---------------------------------------------

    pub fn codecs(vb: *VideoBase, codec: u32, limits: ?*types.VideoEncLimits) u32 {
        const gpu = vb.vcn.gpu orelse return 0;
        if (vb.state == base.STATE_DEAD) return 0;
        if (vb.state == base.STATE_RUNNING and enc.interfaceVersion(vb.vcn.ucode) == null) return 0;
        const into = limits orelse return offered;
        const fixed: types.VideoEncLimits, const kind: enc.Codec = switch (codec) {
            types.VDCODEC_H264 => .{ h264_limits, .h264 },
            types.VDCODEC_H265 => .{ h265_limits, .hevc },
            types.VDCODEC_AV1 => .{ av1_limits, .av1 },
            else => return offered,
        };
        // amdgpu.resource says what is free from 1.28 on.
        const lib = gpu.lib();
        const room = if (lib.version > 1 or lib.revision >= avail_revision) gpu.AvailGPUMemory(amdgpu.GPUAVAIL_LARGEST) else ~@as(u64, 0);
        into.* = limitsIn(kind, fixed, into.formats, room);
        return offered;
    }

    pub fn open(vb: *VideoBase, params: *const types.VideoEncParams) encoding.Error!*Vcn {
        const sys = vb.sys_base;
        if (vb.state == base.STATE_ASLEEP) opening.startVcn(vb);
        if (vb.state != base.STATE_RUNNING) return error.NoEngine;
        _ = vb.vcn.gpu orelse return error.NoEngine;
        const interface = enc.interfaceVersion(vb.vcn.ucode) orelse {
            exec.kprintf(sys, "%s: the AMD video encoder's firmware speaks interface %u.%u, before 1.1\n", .{
                types.VIDEONAME, (vb.vcn.ucode >> 20) & 0xF, (vb.vcn.ucode >> 12) & 0xFF,
            });
            return error.NoEngine;
        };
        var setup = setupOf(params, enc.firmwareMinor(vb.vcn.ucode)) orelse return error.Unsupported;
        setup.interface = interface;

        const memory = sys.AllocMem(@sizeOf(Vcn), exec.MEMF_CLEAR | exec.MEMF_SYSTEM) orelse return error.NoMemory;
        const s: *Vcn = @ptrCast(@alignCast(memory));
        s.* = .{ .vb = vb, .params = params.*, .setup = setup, .encoder_info = infoOf(&setup, params) };
        s.quantisers = .{ .i = setup.qp_i, .p = setup.qp_p };
        if (!s.allocate()) {
            exec.kprintf(sys, "%s: no room for a %u x %u stream on the AMD video encoder\n", .{ types.VIDEONAME, params.width, params.height });
            s.close();
            return error.NoMemory;
        }
        if (!s.begin()) {
            s.close();
            return error.NoEngine;
        }
        const name: [*:0]const u8 = switch (setup.codec) {
            .h264 => "H.264",
            .hevc => "H.265",
            .av1 => "AV1",
        };
        exec.kprintf(sys, "%s: the AMD video encoder began a %u x %u stream, %s profile %u level %u, %u bits, interface %x\n", .{
            types.VIDEONAME, params.width, params.height,   name,
            setup.profile,   setup.level,  setup.bit_depth, interface,
        });
        return s;
    }

    pub fn info(s: *Vcn, into: *types.VideoEncInfo) u32 {
        into.* = s.encoder_info;
        return types.VDERR_OK;
    }

    pub fn feed(s: *Vcn, picture: *const types.VideoEncPicture) u32 {
        if (s.failed != types.VDERR_OK) return s.failed;
        const slot = &s.slots[s.fed % slot_count];
        if (slot.busy) return types.VDERR_FULL;
        if (!planesFit(&s.params, picture)) return types.VDERR_UNSUPPORTED;

        // What the picture is, from its slice header or its frame's.
        const bits = picture.slice orelse return types.VDERR_UNSUPPORTED;
        const bit_count = picture.slice_bits;
        const bytes = bits[0 .. (bit_count + 7) / 8];
        const found = switch (s.setup.codec) {
            .h264 => enc.h264SliceKind(bytes, bit_count, picture.marks.h264),
            .hevc => enc.hevcSliceKind(bytes, bit_count, picture.marks.hevc),
            .av1 => enc.av1FrameKind(bytes, bit_count),
        };
        const kind = found orelse return types.VDERR_UNSUPPORTED;
        var template: enc.Template = undefined;
        var obu: enc.ObuTemplate = undefined;
        makeHeader(&s.setup, bytes, bit_count, &picture.marks, kind.intra, &template, &obu) catch |why| return switch (why) {
            error.Marks => types.VDERR_CORRUPT,
            error.TooLong => types.VDERR_UNSUPPORTED,
        };
        if (picture.kind == types.VEPIC_KEY and !kind.idr) return types.VDERR_CORRUPT;
        if (picture.kind == types.VEPIC_NOT_KEY and kind.idr) return types.VDERR_CORRUPT;
        // An IDR picture is intra: a P picture needs a reference before it.
        if (!kind.intra and s.ref_index == enc.NO_PICTURE) return types.VDERR_CORRUPT;
        if (s.params.rate_control == types.VERC_CQP and picture.qp > s.setup.max_qp) return types.VDERR_UNSUPPORTED;

        // The units to go in front of it.
        if (picture.unit_bytes != 0) {
            const units = picture.units orelse return types.VDERR_UNSUPPORTED;
            if (!s.unitsRoom(slot, picture.unit_bytes)) return types.VDERR_NO_MEMORY;
            @memcpy(slot.units.?[0..picture.unit_bytes], units[0..picture.unit_bytes]);
        }
        slot.unit_bytes = picture.unit_bytes;
        s.copyPicture(slot, picture);
        if (kind.idr) {
            s.ref_index = enc.NO_PICTURE;
            s.since_key = 0;
        }

        var wanted: enc.Quantisers = .{ .i = s.setup.qp_i, .p = s.setup.qp_p };
        if (s.params.rate_control == types.VERC_CQP and picture.qp != 0) {
            const qp = @max(picture.qp, s.setup.min_qp);
            wanted = .{ .i = qp, .p = qp };
        }
        const changed = wanted.i != s.quantisers.i or wanted.p != s.quantisers.p;
        s.quantisers = wanted;

        const recon: u32 = if (s.ref_index == 0) 1 else 0;
        const poc = 2 * s.since_key;
        const referred = !kind.intra;
        // The pitches count elements: a sample, a pair of colour samples,
        // an RGB pixel.
        const rgb = s.setup.space == enc.COLOR_SPACE_RGB;
        const sample: u32 = if (s.setup.bit_depth > 8) 2 else 1;
        s.task +%= 1;
        const told: enc.Picture = .{
            .task = s.task,
            .kind = if (kind.intra) enc.PICTURE_I else enc.PICTURE_P,
            .reference = kind.reference,
            .poc = poc,
            .ref_index = if (referred) s.ref_index else enc.NO_PICTURE,
            .ref_kind = s.ref_kind,
            .ref_poc = s.ref_poc,
            .recon_index = recon,
            .luma = slot.input.device,
            .chroma = if (rgb) slot.input.device else slot.input.device + s.chroma_at,
            .luma_pitch = if (rgb) s.pitch / 4 else s.pitch / sample,
            .chroma_pitch = if (rgb) s.pitch / 4 else s.pitch / (2 * sample),
            .bitstream = slot.bitstream.device,
            .bitstream_bytes = s.bitstream_bytes,
            .feedback = slot.control.device + feedback_at,
            .quantisers = if (changed) wanted else null,
            .template = if (s.setup.codec == .av1) null else &template,
            .obu = if (s.setup.codec == .av1) &obu else null,
            .default_cdf = kind.default_cdf,
        };
        const words = enc.encodeBuffer(&s.ib, &s.setup, &told);
        vcn.fillDevice(slot.control.cpu + feedback_at, 64, 0);
        vcn.copyToDevice(slot.control.cpu, @as([*]const u8, @ptrCast(&s.ib))[0 .. words * 4]);
        slot.sequence = vcn.submitAt(&s.vb.vcn, slot.control.device, words);
        s.last = slot.sequence;
        s.submitted = true;

        slot.busy = true;
        slot.time = picture.time;
        slot.key = kind.idr;
        slot.number = s.fed;
        s.fed +%= 1;
        s.since_key +%= 1;
        s.flushing = false;
        if (kind.reference) {
            s.ref_index = recon;
            s.ref_kind = told.kind;
            s.ref_poc = poc;
        }
        return types.VDERR_OK;
    }

    pub fn receive(s: *Vcn, packet: *types.VideoEncPacket) u32 {
        if (s.failed != types.VDERR_OK) return s.failed;
        if (s.received == s.fed) return types.VDERR_NEED_DATA;
        const slot = &s.slots[s.received % slot_count];
        const out = for (&s.packets, 0..) |*p, n| {
            if (!p.lent) break .{ p, n };
        } else return types.VDERR_FULL;

        if (!vcn.passed(&s.vb.vcn, slot.sequence)) {
            const full = s.fed -% s.received >= slot_count;
            if (!s.flushing and !full) return types.VDERR_NEED_DATA;
            if (!s.waitFor(slot.sequence)) {
                vcn.report(s.vb.sys_base, &s.vb.vcn, "does not finish a picture it was to encode");
                s.failed = types.VDERR_CORRUPT;
                return s.failed;
            }
        }

        var feedback: [9]u32 = undefined;
        for (&feedback, 0..) |*value, n| {
            const at: *volatile u32 = @ptrFromInt(@as(usize, @intCast(slot.control.cpu)) + feedback_at + n * 4);
            value.* = at.*;
        }
        const coded = enc.codedBytes(&feedback);
        if (coded == 0 or coded > s.bitstream_bytes) {
            exec.kprintf(s.vb.sys_base, "%s: the AMD video encoder wrote %u bytes for picture %u (room for %u)\n", .{
                types.VIDEONAME, coded, slot.number, s.bitstream_bytes,
            });
            s.failed = types.VDERR_CORRUPT;
            return s.failed;
        }
        const read = (coded + 63) & ~@as(u32, 63);
        const length = slot.unit_bytes + coded;
        if (!s.packetRoom(out[0], slot.unit_bytes + read)) return types.VDERR_NO_MEMORY;
        const memory = out[0].memory.?;
        if (slot.unit_bytes != 0) @memcpy(memory[0..slot.unit_bytes], slot.units.?[0..slot.unit_bytes]);
        vcn.streamFromDevice(memory + slot.unit_bytes, slot.bitstream.cpu, read);

        out[0].lent = true;
        packet.* = .{
            .data = memory,
            .length = length,
            .coded = coded,
            .flags = if (slot.key) types.VEPKT_KEY else 0,
            .time = slot.time,
            .number = slot.number,
            .private = @intCast(out[1] + 1),
        };
        slot.busy = false;
        s.received +%= 1;
        return types.VDERR_OK;
    }

    pub fn release(s: *Vcn, packet: *types.VideoEncPacket) void {
        if (packet.private == 0 or packet.private > packet_count) return;
        const p = &s.packets[packet.private - 1];
        if (!p.lent or p.memory != packet.data) return;
        p.lent = false;
        packet.data = null;
        packet.private = 0;
    }

    pub fn flush(s: *Vcn) void {
        s.flushing = true;
    }

    pub fn close(s: *Vcn) void {
        const vb = s.vb;
        const sys = vb.sys_base;
        // The chip done with everything it was handed, and the session
        // ended on it; memory it may still write is kept.
        var keep = s.submitted and !s.waitFor(s.last);
        if (!keep and s.begun and vb.state == base.STATE_RUNNING) {
            s.task +%= 1;
            const words = enc.endBuffer(&s.ib, &s.setup, s.task);
            const control = s.slots[0].control;
            vcn.copyToDevice(control.cpu, @as([*]const u8, @ptrCast(&s.ib))[0 .. words * 4]);
            s.last = vcn.submitAt(&vb.vcn, control.device, words);
            keep = !s.waitFor(s.last);
        }
        if (keep) {
            vcn.report(sys, &vb.vcn, "does not answer an encoder's end: its memory is kept");
        } else s.freeDevice();
        for (&s.slots) |*slot| {
            if (slot.units) |units| sys.FreeMem(units, slot.units_room);
        }
        for (&s.packets) |*p| {
            if (p.memory) |memory| sys.FreeMem(memory, p.room);
        }
        if (s.row) |row| sys.FreeMem(row, s.row_bytes);
        sys.FreeMem(s, @sizeOf(Vcn));
    }

    // --- the session on the device ---------------------------------------------

    /// The session's pieces on the device, and the rows' buffer: false
    /// where there is no room.
    fn allocate(s: *Vcn) bool {
        const vb = s.vb;
        const sys = vb.sys_base;
        const gpu = vb.vcn.gpu orelse return false;
        const setup = &s.setup;
        const sizes = sizesOf(s.params.width, setup.coded_width, setup.coded_height, s.params.format);
        s.pitch = sizes.pitch;
        s.chroma_at = sizes.chroma_at;
        s.input_bytes = sizes.input_bytes;
        s.bitstream_bytes = sizes.bitstream_bytes;
        s.encoder_info.largest_packet = s.bitstream_bytes;
        if (!gpu.AllocGPUMemory(enc.session_bytes, 4096, &s.session)) return false;
        if (!gpu.AllocGPUMemory(setup.context.bytes, 4096, &s.context)) return false;
        s.setup.session = s.session.device;
        s.setup.context.address = s.context.device;
        if (setup.codec == .av1) {
            if (!gpu.AllocGPUMemory(enc.av1_cdf_table_bytes, 4096, &s.cdf)) return false;
            vcn.copyToDevice(s.cdf.cpu, av1_cdf.table);
            s.setup.cdf_table = s.cdf.device;
        }
        for (&s.slots) |*slot| {
            if (!gpu.AllocGPUMemory(control_bytes, 4096, &slot.control)) return false;
            if (!gpu.AllocGPUMemory(s.input_bytes, 4096, &slot.input)) return false;
            if (!gpu.AllocGPUMemory(s.bitstream_bytes, 4096, &slot.bitstream)) return false;
        }
        if (s.params.format == types.VEFMT_I420) {
            s.row_bytes = setup.coded_width;
            s.row = @ptrCast(sys.AllocMem(s.row_bytes, exec.MEMF_ANY | exec.MEMF_SYSTEM) orelse return false);
        }
        // The session's buffer starts as zeros; a picture's place is
        // written whole, at the size coded, by each picture.
        vcn.clear(s.session.cpu, enc.session_bytes);
        return true;
    }

    /// The session begun on the firmware: true once it answered.
    fn begin(s: *Vcn) bool {
        const vb = s.vb;
        s.task +%= 1;
        const words = enc.beginBuffer(&s.ib, &s.setup, s.task);
        const control = s.slots[0].control;
        vcn.copyToDevice(control.cpu, @as([*]const u8, @ptrCast(&s.ib))[0 .. words * 4]);
        s.last = vcn.submitAt(&vb.vcn, control.device, words);
        s.submitted = true;
        if (!s.waitFor(s.last)) {
            vcn.report(vb.sys_base, &vb.vcn, "does not answer an encoder's start");
            return false;
        }
        s.begun = true;
        return true;
    }

    fn freeDevice(s: *Vcn) void {
        const gpu = s.vb.vcn.gpu orelse return;
        for ([_]*amdgpu.GPUMemory{ &s.session, &s.context, &s.cdf }) |piece| {
            if (piece.bytes != 0) gpu.FreeGPUMemory(piece);
        }
        for (&s.slots) |*slot| {
            for ([_]*amdgpu.GPUMemory{ &slot.control, &slot.input, &slot.bitstream }) |piece| {
                if (piece.bytes != 0) gpu.FreeGPUMemory(piece);
            }
        }
    }

    /// Waits up to a second for fence `sequence`: true once it passed.
    fn waitFor(s: *Vcn, sequence: u32) bool {
        const sys = s.vb.sys_base;
        const until = sys.UptimeUs() + answer_us;
        while (!vcn.passed(&s.vb.vcn, sequence)) {
            if (sys.UptimeUs() > until) return false;
            var never: exec.Waitable = .{};
            const list = [_]*exec.Waitable{&never};
            _ = sys.WaitForAny(&list, 1, look_us);
        }
        return true;
    }

    // --- the system's memory ---------------------------------------------------------

    fn unitsRoom(s: *Vcn, slot: *Slot, bytes: u32) bool {
        if (slot.units_room >= bytes) return true;
        const sys = s.vb.sys_base;
        if (slot.units) |units| sys.FreeMem(units, slot.units_room);
        slot.units = null;
        slot.units_room = 0;
        const room = alignUp(bytes, 4096);
        slot.units = @ptrCast(sys.AllocMem(room, exec.MEMF_ANY | exec.MEMF_SYSTEM) orelse return false);
        slot.units_room = room;
        return true;
    }

    fn packetRoom(s: *Vcn, p: *Packet, bytes: u32) bool {
        if (p.room >= bytes) return true;
        const sys = s.vb.sys_base;
        if (p.memory) |memory| sys.FreeMem(memory, p.room);
        p.memory = null;
        p.room = 0;
        const room = alignUp(bytes, 64 * 1024);
        p.memory = @ptrCast(sys.AllocMem(room, exec.MEMF_ANY | exec.MEMF_SYSTEM) orelse return false);
        p.room = room;
        return true;
    }

    /// The picture's planes copied into its place on the device at the
    /// size coded: each row's last pixel repeated out to the coded width,
    /// the last row down to the coded height.
    fn copyPicture(s: *Vcn, slot: *const Slot, picture: *const types.VideoEncPicture) void {
        const width = s.params.width;
        const height = s.params.height;
        const columns = s.setup.coded_width;
        const rows = s.setup.coded_height;
        const input = slot.input.cpu;
        switch (s.params.format) {
            types.VEFMT_BGRA32, types.VEFMT_RGBA32 => {
                copyPlane(input, s.pitch, picture.planes[0].?, picture.pitches[0], width, height, 4, columns, rows);
            },
            types.VEFMT_NV12, types.VEFMT_P010 => {
                const sample: u32 = if (s.params.format == types.VEFMT_P010) 2 else 1;
                copyPlane(input, s.pitch, picture.planes[0].?, picture.pitches[0], width, height, sample, columns, rows);
                // A pair of colour samples for each two pixels across.
                copyPlane(input + s.chroma_at, s.pitch, picture.planes[1].?, picture.pitches[1], width / 2, height / 2, 2 * sample, columns / 2, rows / 2);
            },
            else => {
                copyPlane(input, s.pitch, picture.planes[0].?, picture.pitches[0], width, height, 1, columns, rows);
                const row = s.row.?;
                const cb = picture.planes[1].?;
                const cr = picture.planes[2].?;
                for (0..rows / 2) |y| {
                    const from: usize = @min(y, height / 2 - 1);
                    const cb_row = cb + from * picture.pitches[1];
                    const cr_row = cr + from * picture.pitches[2];
                    for (0..width / 2) |x| {
                        row[2 * x] = cb_row[x];
                        row[2 * x + 1] = cr_row[x];
                    }
                    repeatLast(row, width, columns, 2);
                    vcn.copyToDevice(input + s.chroma_at + @as(u64, @intCast(y)) * s.pitch, row[0..columns]);
                }
            },
        }
    }
};

/// The bytes of a row's end that go through a buffer: from the last
/// whole word before its last element - up to 8 bytes and an element of
/// 4 - and up to 63 elements of 4 repeated past it, the most a row is
/// coded wider than the picture (64 columns at a time).
const tail_room = 16 + 64 * 4;

/// A plane of `width` x `height` elements of `element` bytes, its rows
/// `from_pitch` apart at `from`, copied to `to` on the device, rows
/// `pitch` apart, as `columns` x `rows` elements: each row's last element
/// repeated out to `columns`, the last row down to `rows`. A row is
/// written in whole words up to its last element's, its end with the
/// elements repeated through `tail`, so only those are written past it.
fn copyPlane(to: u64, pitch: u32, from: [*]const u8, from_pitch: u32, width: u32, height: u32, element: u32, columns: u32, rows: u32) void {
    const bytes: usize = @as(usize, width) * element;
    const coded_bytes: usize = @as(usize, columns) * element;
    const start = (bytes - element) / 8 * 8;
    var tail: [tail_room]u8 = undefined;
    for (0..rows) |y| {
        const source = from + @as(usize, @min(y, height - 1)) * from_pitch;
        const line = to + @as(u64, @intCast(y)) * pitch;
        vcn.copyToDevice(line, source[0..start]);
        @memcpy(tail[0 .. bytes - start], source[start..bytes]);
        repeatLast(&tail, bytes - start, coded_bytes - start, element);
        vcn.copyToDevice(line + start, tail[0 .. coded_bytes - start]);
    }
}

/// `row`'s last element of `element` bytes, which ends at `bytes`,
/// repeated up to `fill_bytes`.
fn repeatLast(row: [*]u8, bytes: usize, fill_bytes: usize, element: usize) void {
    var at = bytes;
    while (at < fill_bytes) : (at += element) @memcpy(row[at..][0..element], row[bytes - element ..][0..element]);
}

fn alignUp(value: u32, to: u32) u32 {
    return (value + to - 1) / to * to;
}

/// What a session's pictures take on the device: the bytes from one row
/// of a picture's planes to the next, where its colour plane starts, a
/// picture's bytes and the room for its packet.
const Sizes = struct {
    pitch: u32,
    chroma_at: u32,
    input_bytes: u32,
    bitstream_bytes: u32,
};

/// The sizes for pictures `width` across of `format` (VEFMT_*), coded
/// `coded_width` x `coded_height`: 32-bit RGB one plane of four bytes a
/// sample, P010 two of two, the others NV12's two of one - I420's
/// colour is woven into pairs on its way.
fn sizesOf(width: u32, coded_width: u32, coded_height: u32, format: u32) Sizes {
    const sample: u32 = switch (format) {
        types.VEFMT_BGRA32, types.VEFMT_RGBA32 => 4,
        types.VEFMT_P010 => 2,
        else => 1,
    };
    const pitch = alignUp(width * sample, 256);
    const chroma_at = pitch * coded_height;
    return .{
        .pitch = pitch,
        .chroma_at = chroma_at,
        .input_bytes = if (sample == 4) chroma_at else chroma_at + pitch * (coded_height / 2),
        .bitstream_bytes = alignUp(@max(least_bitstream, coded_width * coded_height * 3 / 2), 4096),
    };
}

/// The size `codec` codes a picture `width` x `height` at: H.264's whole
/// macroblocks, 64 columns at a time across for the others, 16 rows
/// down - AV1's two more where the height is a multiple of 8 alone.
fn codedSize(codec: enc.Codec, width: u32, height: u32) [2]u32 {
    return .{
        alignUp(width, if (codec == .h264) 16 else 64),
        if (codec == .av1) enc.av1CodedHeight(height) else alignUp(height, 16),
    };
}

/// `bytes` in whole pages, as amdgpu.resource hands them out.
fn pages(bytes: u32) u64 {
    return (@as(u64, bytes) + 4095) & ~@as(u64, 4095);
}

/// The device's memory a session of `codec` takes for pictures `width`
/// x `height` of `format`: every piece `allocate` asks for, in whole
/// pages - the session, the context with its reconstructed pictures,
/// AV1's CDF table, and each place's control piece, picture and packet.
pub fn deviceBytes(codec: enc.Codec, width: u32, height: u32, format: u32) u64 {
    const coded = codedSize(codec, width, height);
    const sizes = sizesOf(width, coded[0], coded[1], format);
    const bit_depth: u32 = if (format == types.VEFMT_P010) 10 else 8;
    const context = enc.contextFor(codec, coded[0], coded[1], bit_depth);
    var bytes = pages(enc.session_bytes) + pages(context.bytes);
    if (codec == .av1) bytes += pages(enc.av1_cdf_table_bytes);
    return bytes + slot_count * (pages(control_bytes) + pages(sizes.input_bytes) + pages(sizes.bitstream_bytes));
}

/// Whether `room` bytes hold a session of `codec` for pictures `width` x
/// `height` in each format `formats` has a bit for.
fn holds(codec: enc.Codec, width: u32, height: u32, formats: u32, room: u64) bool {
    for (0..32) |format| {
        if (formats & (@as(u32, 1) << @intCast(format)) == 0) continue;
        if (deviceBytes(codec, width, height, @intCast(format)) > room) return false;
    }
    return true;
}

/// `fixed`, a codec's limits, with the most size the largest that `room`
/// bytes of the device's memory hold in each of `formats` - all of
/// `fixed`'s where 0 - the most width and height shrunk in proportion,
/// each to its alignment; both 0 where not even the least size fits.
pub fn limitsIn(codec: enc.Codec, fixed: types.VideoEncLimits, formats: u32, room: u64) types.VideoEncLimits {
    const asked = if (formats & fixed.formats != 0) formats & fixed.formats else fixed.formats;
    var limits = fixed;
    if (holds(codec, fixed.most_width, fixed.most_height, asked, room)) return limits;
    // The widths in steps of the alignment from the least on, each with
    // the height in proportion: the last step that fits, by halves.
    const step = fixed.align_width;
    const first = @max(1, (fixed.least_width + step - 1) / step);
    var fits: u32 = first - 1;
    var fails: u32 = fixed.most_width / step;
    while (fails - fits > 1) {
        const middle = fits + (fails - fits) / 2;
        const width = middle * step;
        if (holds(codec, width, heightFor(fixed, width), asked, room)) fits = middle else fails = middle;
    }
    if (fits < first) {
        limits.most_width = 0;
        limits.most_height = 0;
    } else {
        limits.most_width = fits * step;
        limits.most_height = heightFor(fixed, limits.most_width);
    }
    return limits;
}

/// The height in proportion to `width` of `fixed`'s most size, down to
/// its alignment, and not below its least height.
fn heightFor(fixed: types.VideoEncLimits, width: u32) u32 {
    const height: u32 = @intCast(@as(u64, fixed.most_height) * width / fixed.most_width);
    return @max(fixed.least_height, height / fixed.align_height * fixed.align_height);
}

/// The picture's header as the firmware takes it, for `setup`'s codec:
/// H.264's or H.265's slice header's template into `template`, AV1's
/// frame OBU's instructions into `obu`.
fn makeHeader(setup: *const enc.Setup, bytes: []const u8, bit_count: u32, marks: *const types.VideoEncMarks, intra: bool, template: *enc.Template, obu: *enc.ObuTemplate) enc.TemplateError!void {
    switch (setup.codec) {
        .h264 => template.* = try enc.h264Template(bytes, bit_count, marks.h264),
        .hevc => template.* = try enc.hevcTemplate(bytes, bit_count, marks.hevc, setup.sao, setup.dependent_slices),
        .av1 => obu.* = try enc.av1Template(bytes, bit_count, marks.av1, intra),
    }
}

/// Whether `picture` has the planes the encoder's format has, each with
/// a pitch that holds a row.
fn planesFit(params: *const types.VideoEncParams, picture: *const types.VideoEncPicture) bool {
    const width = params.width;
    return switch (params.format) {
        types.VEFMT_BGRA32, types.VEFMT_RGBA32 => picture.planes[0] != null and picture.pitches[0] >= width * 4,
        types.VEFMT_NV12 => picture.planes[0] != null and picture.planes[1] != null and
            picture.pitches[0] >= width and picture.pitches[1] >= width,
        types.VEFMT_P010 => picture.planes[0] != null and picture.planes[1] != null and
            picture.pitches[0] >= 2 * width and picture.pitches[1] >= 2 * width,
        types.VEFMT_I420 => picture.planes[0] != null and picture.planes[1] != null and picture.planes[2] != null and
            picture.pitches[0] >= width and picture.pitches[1] >= width / 2 and picture.pitches[2] >= width / 2,
        else => false,
    };
}

/// What the firmware is told of a session for `params` - which fit the
/// encoder's limits - without its addresses and interface, for a
/// firmware whose encoder's minor is `minor`: null where it does not
/// code the codec, the profile or the level asked for, or no level holds
/// the size and the rate. H.264 is main profile unless asked; H.265
/// Main, or Main 10 from P010 - the only one it is from; AV1 Main, its
/// qindexes raised to the least the chip codes at.
pub fn setupOf(params: *const types.VideoEncParams, minor: u32) ?enc.Setup {
    const codec: enc.Codec = switch (params.codec) {
        types.VDCODEC_H264 => .h264,
        types.VDCODEC_H265 => .hevc,
        types.VDCODEC_AV1 => .av1,
        else => return null,
    };
    const av1 = codec == .av1;
    const deep = params.format == types.VEFMT_P010;
    const profile: u32 = switch (codec) {
        .h264 => switch (params.profile) {
            0 => 77,
            66, 77, 100 => params.profile,
            else => return null,
        },
        .hevc => switch (params.profile) {
            0 => if (deep) 2 else 1,
            1 => if (deep) return null else 1,
            2 => if (deep) 2 else return null,
            else => return null,
        },
        // Main, seq_profile 0, for 8 bits and 10 alike.
        .av1 => if (params.profile == 0) 0 else return null,
    };
    if (deep and codec == .h264) return null;
    const bit_depth: u32 = if (deep) 10 else 8;
    const coded = codedSize(codec, params.width, params.height);
    const coded_width = coded[0];
    const coded_height = coded[1];
    var setup: enc.Setup = .{
        .codec = codec,
        .bit_depth = bit_depth,
        .width = params.width,
        .height = params.height,
        .coded_width = coded_width,
        .coded_height = coded_height,
        .profile = profile,
        .cabac = profile != 66,
        .rate_num = params.rate_num,
        .rate_den = params.rate_den,
        .qp_i = if (params.qp_i != 0) params.qp_i else if (av1) default_qindex_i else default_qp_i,
        .qp_p = if (params.qp_p != 0) params.qp_p else if (av1) default_qindex_p else default_qp_p,
        .preset = params.preset,
        .context = enc.contextFor(codec, coded_width, coded_height, bit_depth),
    };
    if (av1) {
        setup.min_qp = enc.av1_least_qindex;
        setup.max_qp = enc.av1_most_qindex;
        setup.qp_i = @max(setup.qp_i, setup.min_qp);
        setup.qp_p = @max(setup.qp_p, setup.min_qp);
    }
    // Without a rate to keep to, the rate control's values are nominal.
    switch (params.rate_control) {
        types.VERC_ABR => {
            setup.rate_control = enc.RATE_CONTROL_PEAK_CONSTRAINED_VBR;
            setup.target_rate = params.bit_rate;
            setup.peak_rate = if (params.peak_rate != 0) @max(params.peak_rate, params.bit_rate) else params.bit_rate *| 2;
            setup.buffer_bits = if (params.buffer_bits != 0) params.buffer_bits else params.bit_rate;
            setup.enforce_hrd = true;
        },
        types.VERC_CBR => {
            setup.rate_control = enc.RATE_CONTROL_CBR;
            setup.target_rate = params.bit_rate;
            setup.peak_rate = params.bit_rate;
            setup.buffer_bits = if (params.buffer_bits != 0) params.buffer_bits else params.bit_rate;
            setup.enforce_hrd = true;
            setup.filler = true;
        },
        else => {
            setup.rate_control = enc.RATE_CONTROL_NONE;
            setup.target_rate = 16_000;
            setup.peak_rate = 32_000;
            setup.buffer_bits = 20_000_000;
        },
    }
    const kept = params.rate_control != types.VERC_CQP;
    const peak = if (kept) setup.peak_rate else 0;
    const buffer = if (kept) setup.buffer_bits else 0;
    switch (codec) {
        .h264 => {
            const lowest = enc.h264Level(coded_width / 16, coded_height / 16, params.rate_num, params.rate_den, peak, buffer, profile) orelse return null;
            if (params.level == 0) {
                setup.level = lowest;
            } else {
                if (params.level < lowest or params.level > enc.most_level or !enc.isLevel(params.level)) return null;
                setup.level = params.level;
            }
        },
        .hevc => {
            const lowest = enc.hevcLevel(coded_width, coded_height, params.rate_num, params.rate_den, peak, buffer) orelse return null;
            if (lowest > enc.most_hevc_level) return null;
            if (params.level == 0) {
                setup.level = lowest;
            } else {
                if (params.level < lowest or params.level > enc.most_hevc_level or !enc.isHevcLevel(params.level)) return null;
                setup.level = params.level;
            }
            const features = enc.hevcFeatures(minor, kept);
            setup.sao = params.preset != types.VEPRESET_SPEED;
            setup.transform_skip = features.transform_skip;
            setup.cu_qp_delta = features.cu_qp_delta;
            setup.dependent_slices = features.dependent_slices;
        },
        .av1 => {
            const lowest = enc.av1Level(coded_width, coded_height, params.rate_num, params.rate_den, peak) orelse return null;
            if (params.level == 0) {
                setup.level = lowest;
            } else {
                if (params.level < lowest or params.level > enc.most_av1_level or !enc.isAv1Level(params.level)) return null;
                setup.level = params.level;
            }
            setup.tiles = enc.av1Tiles(coded_width, coded_height);
        },
    }
    // YUV goes in as it is; RGB is turned into it, full range in, video
    // range out unless asked otherwise.
    switch (params.format) {
        types.VEFMT_BGRA32, types.VEFMT_RGBA32 => {
            setup.packing = if (params.format == types.VEFMT_BGRA32) enc.COLOR_PACKING_A8R8G8B8 else enc.COLOR_PACKING_A8B8G8R8;
            setup.space = enc.COLOR_SPACE_RGB;
            setup.subsampling = enc.CHROMA_SUBSAMPLING_4_4_4;
            setup.input_range = enc.COLOR_RANGE_FULL;
            setup.output_range = if (params.flags & types.VEF_FULL_RANGE != 0) enc.COLOR_RANGE_FULL else enc.COLOR_RANGE_STUDIO;
        },
        else => {
            setup.packing = if (deep) enc.COLOR_PACKING_P010 else enc.COLOR_PACKING_NV12;
            setup.space = enc.COLOR_SPACE_YUV;
            setup.subsampling = enc.CHROMA_SUBSAMPLING_4_2_0;
            setup.input_range = enc.COLOR_RANGE_FULL;
            setup.output_range = enc.COLOR_RANGE_FULL;
        },
    }
    return setup;
}

/// What GetVideoEncoderInfo says of a session set up as `setup`: the
/// picture parameter set the firmware codes against - init QP 26, no
/// chroma offset, deblocking on with no offsets, CABAC's first tables;
/// H.264's without 8x8 transforms, H.265's coding as the setup has it,
/// its blocks the firmware's - one reference picture. AV1 has its
/// profile, level, size, depth and reference alone.
pub fn infoOf(setup: *const enc.Setup, params: *const types.VideoEncParams) types.VideoEncInfo {
    var info: types.VideoEncInfo = .{
        .profile = setup.profile,
        .level = setup.level,
        .coded_width = setup.coded_width,
        .coded_height = setup.coded_height,
        .references = 1,
        .gop = encoding.gopOf(params),
        .largest_packet = 0,
        .flags = 0,
        .init_qp = 26,
        .chroma_qp_offset = 0,
        .deblocking = 0,
        .alpha_offset = 0,
        .beta_offset = 0,
        .cabac_init_idc = 0,
        .bit_depth = @intCast(setup.bit_depth),
    };
    switch (setup.codec) {
        .h264 => {
            if (setup.cabac) info.flags |= types.VEINFO_CABAC;
        },
        .hevc => {
            if (setup.sao) info.flags |= types.VEINFO_SAO;
            if (setup.amp) info.flags |= types.VEINFO_AMP;
            if (setup.strong_smoothing) info.flags |= types.VEINFO_STRONG_SMOOTHING;
            if (setup.transform_skip) info.flags |= types.VEINFO_TRANSFORM_SKIP;
            if (setup.cu_qp_delta) info.flags |= types.VEINFO_CU_QP_DELTA;
            if (setup.dependent_slices) info.flags |= types.VEINFO_DEPENDENT_SLICES;
            info.log2_min_cb = enc.hevc_log2_min_cb;
            info.log2_ctb = enc.hevc_log2_ctb;
            info.log2_min_tb = enc.hevc_log2_min_tb;
            info.log2_max_tb = enc.hevc_log2_max_tb;
            info.depth_inter = enc.hevc_transform_depth;
            info.depth_intra = enc.hevc_transform_depth;
        },
        .av1 => info.init_qp = 0,
    }
    return info;
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "a session set up from the parameters: profile, level, rates, colour" {
    // 1080p at 30, constant QP, NV12: main profile, CABAC, 4.0, nominal
    // rates (radv_video_enc.c:178-192), YUV full range both ways
    // (radeon_vcn_enc.c:1589-1593).
    var params: types.VideoEncParams = .{ .width = 1920, .height = 1080 };
    var setup = setupOf(&params, 24).?;
    try testing.expectEqual(@as(u32, 77), setup.profile);
    try testing.expect(setup.cabac);
    try testing.expectEqual(@as(u32, 40), setup.level);
    try testing.expectEqual(@as(u32, 1088), setup.coded_height);
    try testing.expectEqual(enc.RATE_CONTROL_NONE, setup.rate_control);
    try testing.expectEqual(@as(u32, 22), setup.qp_i);
    try testing.expectEqual(@as(u32, 24), setup.qp_p);
    try testing.expectEqual(enc.COLOR_PACKING_NV12, setup.packing);
    try testing.expectEqual(enc.COLOR_RANGE_FULL, setup.output_range);
    var info = infoOf(&setup, &params);
    try testing.expectEqual(types.VEINFO_CABAC, info.flags);
    try testing.expectEqual(@as(u32, 60), info.gop);
    try testing.expectEqual(@as(i32, 26), info.init_qp);

    // An average rate: peak twice it, a second's buffer, the level for
    // the peak; a constant one fills.
    params = .{ .width = 1920, .height = 1080, .rate_control = types.VERC_ABR, .bit_rate = 15_000_000 };
    setup = setupOf(&params, 24).?;
    try testing.expectEqual(enc.RATE_CONTROL_PEAK_CONSTRAINED_VBR, setup.rate_control);
    try testing.expectEqual(@as(u32, 30_000_000), setup.peak_rate);
    try testing.expectEqual(@as(u32, 15_000_000), setup.buffer_bits);
    try testing.expectEqual(@as(u32, 41), setup.level);
    try testing.expect(!setup.filler);
    params.rate_control = types.VERC_CBR;
    setup = setupOf(&params, 24).?;
    try testing.expectEqual(enc.RATE_CONTROL_CBR, setup.rate_control);
    try testing.expect(setup.filler and setup.enforce_hrd);
    try testing.expectEqual(@as(u32, 40), setup.level);

    // Baseline codes CAVLC; a profile it does not code, a level too low
    // or not a level.
    params = .{ .width = 1280, .height = 720, .profile = 66 };
    setup = setupOf(&params, 24).?;
    try testing.expect(!setup.cabac);
    info = infoOf(&setup, &params);
    try testing.expectEqual(@as(u32, 0), info.flags);
    params.profile = 110;
    try testing.expect(setupOf(&params, 24) == null);
    params = .{ .width = 1920, .height = 1080, .level = 31 };
    try testing.expect(setupOf(&params, 24) == null);
    params.level = 43;
    try testing.expect(setupOf(&params, 24) == null);
    params.level = 51;
    try testing.expectEqual(@as(u32, 51), setupOf(&params, 24).?.level);

    // RGB through the converter: full range in, video range out unless
    // asked (radeon_vcn_enc.c:478-525, 2012-2020).
    params = .{ .width = 1280, .height = 720, .format = types.VEFMT_BGRA32 };
    setup = setupOf(&params, 24).?;
    try testing.expectEqual(enc.COLOR_PACKING_A8R8G8B8, setup.packing);
    try testing.expectEqual(enc.COLOR_SPACE_RGB, setup.space);
    try testing.expectEqual(enc.CHROMA_SUBSAMPLING_4_4_4, setup.subsampling);
    try testing.expectEqual(enc.COLOR_RANGE_STUDIO, setup.output_range);
    params = .{ .width = 1280, .height = 720, .format = types.VEFMT_RGBA32, .flags = types.VEF_FULL_RANGE };
    setup = setupOf(&params, 24).?;
    try testing.expectEqual(enc.COLOR_PACKING_A8B8G8R8, setup.packing);
    try testing.expectEqual(enc.COLOR_RANGE_FULL, setup.output_range);
}

test "a picture's planes: as many as its format has, each pitch a row at least" {
    const params: types.VideoEncParams = .{ .width = 640, .height = 480 };
    var room: [8]u8 = undefined;
    var picture: types.VideoEncPicture = .{ .planes = .{ &room, &room, null }, .pitches = .{ 640, 640, 0 } };
    try testing.expect(planesFit(&params, &picture));
    picture.pitches[1] = 320;
    try testing.expect(!planesFit(&params, &picture));
    const planar: types.VideoEncParams = .{ .width = 640, .height = 480, .format = types.VEFMT_I420 };
    picture = .{ .planes = .{ &room, &room, &room }, .pitches = .{ 640, 320, 320 } };
    try testing.expect(planesFit(&planar, &picture));
    picture.planes[2] = null;
    try testing.expect(!planesFit(&planar, &picture));
    const rgb: types.VideoEncParams = .{ .width = 640, .height = 480, .format = types.VEFMT_BGRA32 };
    picture = .{ .planes = .{ &room, null, null }, .pitches = .{ 2560, 0, 0 } };
    try testing.expect(planesFit(&rgb, &picture));
    picture.pitches[0] = 2556;
    try testing.expect(!planesFit(&rgb, &picture));
}

test "an H.265 session set up: profile, level, coding, colour" {
    // 1080p at 30, constant QP, NV12, the speed preset: Main, coded
    // 1920 x 1088 (64 x 16, radeon_vcn_enc.c:610-641), level 4, no SAO at
    // the speed preset (radeon_vcn_enc.c:33-38), transform skip on
    // minor 24, no QP per coding unit without a rate.
    var params: types.VideoEncParams = .{ .codec = types.VDCODEC_H265, .width = 1920, .height = 1080 };
    var setup = setupOf(&params, 24).?;
    try testing.expectEqual(enc.Codec.hevc, setup.codec);
    try testing.expectEqual(@as(u32, 1), setup.profile);
    try testing.expectEqual(@as(u32, 120), setup.level);
    try testing.expectEqual(@as(u32, 1920), setup.coded_width);
    try testing.expectEqual(@as(u32, 1088), setup.coded_height);
    try testing.expect(!setup.sao and setup.transform_skip and !setup.cu_qp_delta and !setup.dependent_slices);
    var info = infoOf(&setup, &params);
    try testing.expectEqual(types.VEINFO_AMP | types.VEINFO_STRONG_SMOOTHING | types.VEINFO_TRANSFORM_SKIP, info.flags);
    try testing.expectEqual(@as(u8, 3), info.log2_min_cb);
    try testing.expectEqual(@as(u8, 6), info.log2_ctb);
    try testing.expectEqual(@as(u8, 2), info.log2_min_tb);
    try testing.expectEqual(@as(u8, 5), info.log2_max_tb);
    try testing.expectEqual(@as(u8, 4), info.depth_inter);
    try testing.expectEqual(@as(u8, 8), info.bit_depth);
    try testing.expectEqual(@as(i32, 26), info.init_qp);

    // A rate kept to at a slower preset: SAO, a QP per coding unit, the
    // level for the peak; dependent segments before minor 23.
    params = .{ .codec = types.VDCODEC_H265, .width = 1920, .height = 1080, .rate_control = types.VERC_ABR, .bit_rate = 8_000_000, .preset = types.VEPRESET_BALANCE };
    setup = setupOf(&params, 22).?;
    try testing.expect(setup.sao and setup.cu_qp_delta and setup.dependent_slices);
    try testing.expectEqual(@as(u32, 123), setup.level);
    info = infoOf(&setup, &params);
    try testing.expect(info.flags & types.VEINFO_SAO != 0 and info.flags & types.VEINFO_CU_QP_DELTA != 0 and info.flags & types.VEINFO_DEPENDENT_SLICES != 0);

    // Main 10 from P010 alone: 10 bits in and out, the 16-bit tiles.
    params = .{ .codec = types.VDCODEC_H265, .width = 3840, .height = 2160, .format = types.VEFMT_P010 };
    setup = setupOf(&params, 24).?;
    try testing.expectEqual(@as(u32, 2), setup.profile);
    try testing.expectEqual(@as(u32, 10), setup.bit_depth);
    try testing.expectEqual(@as(u32, 150), setup.level);
    try testing.expectEqual(enc.COLOR_PACKING_P010, setup.packing);
    try testing.expectEqual(@as(u32, 0x10000000), setup.context.swizzle);
    try testing.expectEqual(@as(u8, 10), infoOf(&setup, &params).bit_depth);
    params.profile = 1;
    try testing.expect(setupOf(&params, 24) == null);
    params = .{ .codec = types.VDCODEC_H265, .width = 1920, .height = 1080, .profile = 2 };
    try testing.expect(setupOf(&params, 24) == null);
    params = .{ .codec = types.VDCODEC_H264, .width = 1920, .height = 1080, .format = types.VEFMT_P010 };
    try testing.expect(setupOf(&params, 24) == null);

    // A width not of whole coding tree blocks; the levels asked for.
    params = .{ .codec = types.VDCODEC_H265, .width = 1366, .height = 768 };
    setup = setupOf(&params, 24).?;
    try testing.expectEqual(@as(u32, 1408), setup.coded_width);
    params = .{ .codec = types.VDCODEC_H265, .width = 1920, .height = 1080, .level = 93 };
    try testing.expect(setupOf(&params, 24) == null);
    params.level = 91;
    try testing.expect(setupOf(&params, 24) == null);
    params.level = 186;
    try testing.expect(setupOf(&params, 24) == null);
    params.level = 150;
    try testing.expectEqual(@as(u32, 150), setupOf(&params, 24).?.level);
    params = .{ .codec = types.VDCODEC_VP9, .width = 1920, .height = 1080 };
    try testing.expect(setupOf(&params, 24) == null);
}

test "an AV1 session set up: profile, level, size, qindexes, tiles" {
    // 1080p at 30, constant quantisers: Main, coded 1920 x 1082
    // (radeon_vcn_enc.c:904-911), level 4.0, the qindexes of QP 22 and
    // 24, kept within 8 and 255 (ac_video.c:561-564), one tile.
    var params: types.VideoEncParams = .{ .codec = types.VDCODEC_AV1, .width = 1920, .height = 1080 };
    var setup = setupOf(&params, 24).?;
    try testing.expectEqual(enc.Codec.av1, setup.codec);
    try testing.expectEqual(@as(u32, 0), setup.profile);
    try testing.expectEqual(@as(u32, 8), setup.level);
    try testing.expectEqual(@as(u32, 1920), setup.coded_width);
    try testing.expectEqual(@as(u32, 1082), setup.coded_height);
    try testing.expectEqual(@as(u32, 56), setup.qp_i);
    try testing.expectEqual(@as(u32, 73), setup.qp_p);
    try testing.expectEqual(@as(u32, 8), setup.min_qp);
    try testing.expectEqual(@as(u32, 255), setup.max_qp);
    try testing.expectEqual(@as(u32, 1), setup.tiles);
    try testing.expectEqual(@as(u32, 947200), setup.context.intermediate_bytes);
    const info = infoOf(&setup, &params);
    try testing.expectEqual(@as(u32, 0), info.flags);
    try testing.expectEqual(@as(i32, 0), info.init_qp);
    try testing.expectEqual(@as(u32, 1082), info.coded_height);

    // A qindex below the chip's least is raised to it; P010 is 10 bits;
    // past 4096 across, two tile columns; a level asked for.
    params = .{ .codec = types.VDCODEC_AV1, .width = 1280, .height = 720, .qp_i = 2, .qp_p = 200 };
    setup = setupOf(&params, 24).?;
    try testing.expectEqual(@as(u32, 8), setup.qp_i);
    try testing.expectEqual(@as(u32, 200), setup.qp_p);
    try testing.expectEqual(@as(u32, 720), setup.coded_height);
    params = .{ .codec = types.VDCODEC_AV1, .width = 3840, .height = 2160, .format = types.VEFMT_P010 };
    setup = setupOf(&params, 24).?;
    try testing.expectEqual(@as(u32, 10), setup.bit_depth);
    try testing.expectEqual(@as(u32, 12), setup.level);
    try testing.expectEqual(enc.COLOR_PACKING_P010, setup.packing);
    params = .{ .codec = types.VDCODEC_AV1, .width = 5120, .height = 1440 };
    setup = setupOf(&params, 24).?;
    try testing.expectEqual(@as(u32, 2), setup.tiles);
    params = .{ .codec = types.VDCODEC_AV1, .width = 1920, .height = 1080, .level = 9 };
    try testing.expectEqual(@as(u32, 9), setupOf(&params, 24).?.level);
    params.level = 4;
    try testing.expect(setupOf(&params, 24) == null);
    params.level = 2;
    try testing.expect(setupOf(&params, 24) == null);
    params = .{ .codec = types.VDCODEC_AV1, .width = 1920, .height = 1080, .profile = 1 };
    try testing.expect(setupOf(&params, 24) == null);
}

test "the most size as far as the device's memory holds a session: shrunk in proportion where it does not" {
    const mib: u64 = 1024 * 1024;
    // AV1 at 8192 x 4352: two places of a picture and its packet, the
    // context's two reconstructed pictures - 307 MiB from NV12, 511 from
    // P010, 477 from 32-bit RGB.
    const nv12 = deviceBytes(.av1, 8192, 4352, types.VEFMT_NV12);
    try testing.expect(nv12 > 306 * mib and nv12 < 308 * mib);
    try testing.expectEqual(nv12, deviceBytes(.av1, 8192, 4352, types.VEFMT_I420));
    const deep = deviceBytes(.av1, 8192, 4352, types.VEFMT_P010);
    try testing.expect(deep > 510 * mib and deep < 512 * mib);
    const rgb = deviceBytes(.av1, 8192, 4352, types.VEFMT_BGRA32);
    try testing.expect(rgb > 476 * mib and rgb < 478 * mib);

    // Room for it all: the limits as they are.
    var limits = limitsIn(.av1, av1_limits, 0, 600 * mib);
    try testing.expectEqual(av1_limits, limits);
    // The 384 MiB a Radeon 780M hands out, nothing else taken: NV12 to
    // the most, every format to what P010 fits in it.
    limits = limitsIn(.av1, av1_limits, 1 << types.VEFMT_NV12, 384 * mib);
    try testing.expectEqual(@as(u32, 8192), limits.most_width);
    try testing.expectEqual(@as(u32, 4352), limits.most_height);
    limits = limitsIn(.av1, av1_limits, 0, 384 * mib);
    try testing.expect(limits.most_width < 8192 and limits.most_width % 64 == 0 and limits.most_height % 16 == 0);
    try testing.expect(deviceBytes(.av1, limits.most_width, limits.most_height, types.VEFMT_P010) <= 384 * mib);
    try testing.expect(deviceBytes(.av1, limits.most_width + 64, heightFor(av1_limits, limits.most_width + 64), types.VEFMT_P010) > 384 * mib);
    try testing.expectEqual(@as(u32, 7040), limits.most_width);
    try testing.expectEqual(@as(u32, 3728), limits.most_height);
    try testing.expectEqual(av1_limits.formats, limits.formats);
    // 250 MiB free: NV12 shrunk too, the least size and the steps kept.
    limits = limitsIn(.av1, av1_limits, 1 << types.VEFMT_NV12, 250 * mib);
    try testing.expectEqual(@as(u32, 7360), limits.most_width);
    try testing.expectEqual(@as(u32, 3904), limits.most_height);
    try testing.expect(deviceBytes(.av1, 7360, 3904, types.VEFMT_NV12) <= 250 * mib);
    try testing.expectEqual(av1_limits.least_width, limits.least_width);
    try testing.expectEqual(av1_limits.align_width, limits.align_width);
    // H.264's 4096 x 2304 fits in far less; a format the codec does not
    // take is no format asked about.
    limits = limitsIn(.h264, h264_limits, 1 << types.VEFMT_P010, 160 * mib);
    try testing.expectEqual(h264_limits, limits);
    // Not even the least size: none. H.265's least, 130 across, is past
    // the first step: room for 192 x 128 alone is that.
    limits = limitsIn(.hevc, h265_limits, 0, 1 * mib);
    try testing.expectEqual(@as(u32, 0), limits.most_width);
    try testing.expectEqual(@as(u32, 0), limits.most_height);
    const least = deviceBytes(.hevc, 192, 128, types.VEFMT_P010);
    limits = limitsIn(.hevc, h265_limits, 1 << types.VEFMT_P010, least);
    try testing.expectEqual(@as(u32, 192), limits.most_width);
    try testing.expectEqual(@as(u32, 128), limits.most_height);
}

test "a session's pieces as allocate takes them: the sizes the limits count" {
    const params: types.VideoEncParams = .{ .codec = types.VDCODEC_H265, .width = 1920, .height = 1080, .format = types.VEFMT_P010 };
    const setup = setupOf(&params, 24).?;
    const sizes = sizesOf(params.width, setup.coded_width, setup.coded_height, params.format);
    try testing.expectEqual(@as(u32, 3840), sizes.pitch);
    try testing.expectEqual(@as(u32, 3840 * 1088), sizes.chroma_at);
    try testing.expectEqual(@as(u32, 3840 * 1088 * 3 / 2), sizes.input_bytes);
    try testing.expectEqual(@as(u32, 1920 * 1088 * 3 / 2), sizes.bitstream_bytes);
    try testing.expectEqual(pages(enc.session_bytes) + pages(setup.context.bytes) + 2 * (8192 + pages(sizes.input_bytes) + pages(sizes.bitstream_bytes)), deviceBytes(.hevc, 1920, 1080, types.VEFMT_P010));
    // RGB: one plane of four bytes a sample.
    const rgb = sizesOf(1280, 1280, 720, types.VEFMT_BGRA32);
    try testing.expectEqual(@as(u32, 5120 * 720), rgb.input_bytes);
}

test "a P010 picture's planes: two, each pitch two bytes a sample" {
    const params: types.VideoEncParams = .{ .codec = types.VDCODEC_H265, .width = 640, .height = 480, .format = types.VEFMT_P010 };
    var room: [8]u8 = undefined;
    var picture: types.VideoEncPicture = .{ .planes = .{ &room, &room, null }, .pitches = .{ 1280, 1280, 0 } };
    try testing.expect(planesFit(&params, &picture));
    picture.pitches[1] = 640;
    try testing.expect(!planesFit(&params, &picture));
}

test "a picture copied at the size coded: its last column and its last row repeated into the rest, nothing written past it" {
    // 70 x 40 coded 128 x 42 in AV1 - 58 columns more, and the two rows
    // of a height that is a multiple of 8 alone - and 70 x 36 coded
    // 80 x 48 in H.264, from each format.
    const cases = [_]struct { codec: u32, width: u32, height: u32, columns: u32, rows: u32 }{
        .{ .codec = types.VDCODEC_AV1, .width = 70, .height = 40, .columns = 128, .rows = 42 },
        .{ .codec = types.VDCODEC_H264, .width = 70, .height = 36, .columns = 80, .rows = 48 },
    };
    const formats = [_]u32{ types.VEFMT_NV12, types.VEFMT_I420, types.VEFMT_P010, types.VEFMT_BGRA32 };
    const untouched: u8 = 0xEE;
    var device: [2 * 512 * 48 * 2]u8 align(8) = undefined;
    var source: [3][4 * 80 * 48]u8 = undefined;
    for (&source, 0..) |*plane, n| {
        for (plane, 0..) |*byte, at| byte.* = @truncate(at * 7 + n * 31 + at / 97);
    }
    var row: [128]u8 = undefined;
    for (cases) |case| {
        for (formats) |format| {
            if (case.codec == types.VDCODEC_H264 and format == types.VEFMT_P010) continue;
            const params: types.VideoEncParams = .{ .codec = case.codec, .width = case.width, .height = case.height, .format = format };
            const setup = setupOf(&params, 24).?;
            try testing.expectEqual(case.columns, setup.coded_width);
            try testing.expectEqual(case.rows, setup.coded_height);
            const sizes = sizesOf(params.width, setup.coded_width, setup.coded_height, format);
            var s: Vcn = undefined;
            s.params = params;
            s.setup = setup;
            s.pitch = sizes.pitch;
            s.chroma_at = sizes.chroma_at;
            s.row = &row;
            var slot: Slot = .{};
            slot.input.cpu = @intFromPtr(&device);
            @memset(&device, untouched);
            const sample: u32 = switch (format) {
                types.VEFMT_BGRA32 => 4,
                types.VEFMT_P010 => 2,
                else => 1,
            };
            // Rows a little longer than the picture's, each plane its
            // own: NV12's and P010's colour as wide as the brightness.
            const colour_row = if (format == types.VEFMT_I420) case.width / 2 else case.width * sample;
            const pitches = [3]u32{ case.width * sample + 6, colour_row + 10, case.width / 2 + 3 };
            const picture: types.VideoEncPicture = .{ .planes = .{ &source[0], &source[1], &source[2] }, .pitches = pitches };
            s.copyPicture(&slot, &picture);

            // The brightness - or RGB's one plane - each element the
            // picture's nearest, the row past the size coded untouched
            // where the pitch leaves room past it.
            const element = sample;
            const past = case.columns * element < sizes.pitch;
            for (0..case.rows) |y| {
                const line = device[y * sizes.pitch ..];
                const from = source[0][@min(y, case.height - 1) * pitches[0] ..];
                for (0..case.columns) |x| {
                    const at = @min(x, case.width - 1) * element;
                    try testing.expectEqualSlices(u8, from[at..][0..element], line[x * element ..][0..element]);
                }
                if (past) try testing.expectEqual(untouched, line[case.columns * element]);
            }
            if (format == types.VEFMT_BGRA32) {
                try testing.expectEqual(untouched, device[case.rows * sizes.pitch]);
                continue;
            }
            // The colour: a pair of samples for each two pixels across,
            // from one plane or woven from I420's two.
            for (0..case.rows / 2) |y| {
                const line = device[sizes.chroma_at + y * sizes.pitch ..];
                const from_y = @min(y, case.height / 2 - 1);
                for (0..case.columns / 2) |x| {
                    const from_x = @min(x, case.width / 2 - 1);
                    if (format == types.VEFMT_I420) {
                        try testing.expectEqual(source[1][from_y * pitches[1] + from_x], line[2 * x]);
                        try testing.expectEqual(source[2][from_y * pitches[2] + from_x], line[2 * x + 1]);
                    } else {
                        const pair = 2 * element;
                        try testing.expectEqualSlices(u8, source[1][from_y * pitches[1] + from_x * pair ..][0..pair], line[x * pair ..][0..pair]);
                    }
                }
                if (past) try testing.expectEqual(untouched, line[case.columns * element]);
            }
            try testing.expectEqual(untouched, device[sizes.chroma_at + case.rows / 2 * sizes.pitch]);
        }
    }
}
