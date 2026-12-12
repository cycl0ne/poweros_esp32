// SPDX-License-Identifier: MIT
//! uac.device's ways in: a USB microphone - a headset's, a webcam's, one
//! on its own - as a source of rta.library, which audio.device records
//! from as it records from a board's codec.
//!
//! **What it takes** is a streaming interface with a setting to record
//! from (`stream.zig`): an isochronous IN endpoint, linear PCM, one or
//! two channels of 16, 24 or 32 bits. Its modes are the rates its
//! settings offer, 48 kHz first - the default - then the others from the
//! highest down; it runs at the rate of the mode it is started in, and
//! audio.device converts from that. Not taken is an endpoint that sends
//! more often than every millisecond, nor an interface on a bus whose
//! controller has no isochronous transfers: a packet asked for as it is
//! bound comes back IOERR_NOCMD.
//!
//! **A bound way in** is a source of the driver "uac", named as the
//! device names its product, at priority 35 - ahead of the board's own
//! ways in and of a machine's microphones and line in, the first of which
//! is at 30: plugging one in is choosing it, so it is the one recorded
//! from. It is made as the device is plugged in and deleted as it goes.
//! Deleted while something records from it, the recording task is told
//! (AUDIOSRCF_GONE) and stops it, and only then is it given back: the
//! unbind waits for that.
//!
//! **Recording** is four isochronous transfers of ten milliseconds'
//! packets, each on a pipe of its own, all sent at the start: the
//! controller fills one after the other, and each comes back to a port
//! that raises the recording task's signal. When the task asks for the
//! buffer filled (`buffer`), the transfers that came back are gathered
//! into the source's ring of four buffers, in the order they came, and
//! each is sent again once all its frames are in; where one would fill a
//! second buffer before the first is taken, the rest waits, and the task
//! is woken again for it. A packet the controller lost is a packet's
//! frames of silence, and the frames the endpoint went without before a
//! transfer - the bus ran out of transfers to fill - as many: the
//! recording keeps its time, and each transfer with either is counted an
//! overrun. Started, the interface is put in the mode's setting, its
//! rate set where the endpoint has the control, and the pipes set for
//! the setting's packets; stopped, the transfers are taken back and the
//! interface goes back to its empty setting.
//!
//! **The gain** is the feature unit's on the way from the microphone:
//! where it has them, the mute is lifted and the volume set to 0 dB,
//! within the unit's range, at every start. An automatic gain control is
//! left as the device has it.

const sdk = @import("sdk");
const exec = sdk.exec;
const usb = sdk.usb;
const d = usb.descriptors;
const usbhc = sdk.devices.usbhc;
const rta = sdk.rta;
const utility = sdk.utility;
const TagItem = utility.TagItem;
const err = rta.errors;
const uac = @import("uac.zig");
const stream = @import("stream.zig");

/// A transfer's milliseconds, and the transfers on the bus at once.
const transfer_ms = 10;
const transfers = 4;
/// The most packets a transfer has - one a millisecond - and the most
/// bytes one brings: an isochronous packet's at full and high speed.
const most_packets = transfer_ms;
const most_packet = 1024;
/// A source buffer's frames, and the buffers its ring goes round.
const buffer_frames = 480;
const ring_buffers = 4;
/// Its place on rta.library's list of sources: ahead of a board's own
/// and of a machine's microphones and line in, the first of which is at
/// 30.
const priority = 35;
/// The bytes of a mode's name, with its NUL.
const mode_name_len = 24;

/// A source's tag, this driver's own: the way in it is.
pub const UAC_Microphone = utility.TAG_USER | 0x5542;

/// A bound way in: its device and interface, its modes, feature unit and
/// source, its pipes and what they bring.
pub const Microphone = struct {
    base: *uac.Base,
    device: *usb.USBDevice,
    interface: u8,
    high_speed: bool,
    /// The rates it records at with the setting for each, and
    /// rta.library's modes of them.
    modes: [stream.max_input_modes]stream.InputMode,
    mode_count: u32,
    rta_modes: [stream.max_input_modes]rta.AudioMode,
    mode_names: [stream.max_input_modes][mode_name_len]u8,
    feature: ?stream.Feature,
    range: ?uac.Range,
    source: ?*rta.AudioSource,
    name: [uac.name_len]u8,
    pipes: [transfers]*usb.USBPipe,
    /// The port the transfers come back to: the recording task's signal
    /// while started, nobody's otherwise; the task and its signal.
    port: exec.MsgPort,
    recorder: ?*exec.Task,
    record_mask: u32,
    /// The mode started in: its setting and rate, a transfer's packets
    /// and the bytes of room for each, the frames a lost one stands for.
    setting: stream.Setting,
    rate: u32,
    packets: u32,
    room: u32,
    lost: u32,
    /// Which transfers are on the bus.
    out: [transfers]u8,
    /// The transfers back and not yet gathered, in the order they came:
    /// `waiting` of them from `next` on, and how far the first one is.
    back: [transfers]u8,
    next: u32,
    waiting: u32,
    cursor: stream.Cursor,
    /// Set until the first transfer after a start has been begun.
    first: u8,
    ring: stream.Ring,
    /// Set by the unbind: nothing is sent after it.
    leaving: u8,
    /// Who waits for the source to be gone, on which signal.
    unbinder: ?*exec.Task,
    unbind_signal: i8,
    lists: [transfers][most_packets]usbhc.UsbIsoPacket,
    samples: [ring_buffers * buffer_frames * 2]i16,
    data: [transfers][most_packets * most_packet]u8,
};

fn microphoneOf(source: *rta.AudioSource) *Microphone {
    const held: **Microphone = @ptrCast(@alignCast(source.instance.?));
    return held.*;
}

// --- binding ----------------------------------------------------------------------

/// The modes of the interface's settings whose packets the pipes carry:
/// a millisecond apart or more, no bigger than a packet can be.
fn findModes(microphone: *Microphone, config: []const u8) void {
    var found: [stream.max_input_modes]stream.InputMode = undefined;
    const count = stream.findInputModes(config, microphone.interface, &found);
    microphone.mode_count = 0;
    for (found[0..count]) |mode| {
        if (stream.packetMs(mode.setting, microphone.high_speed) == null) continue;
        if (mode.setting.max_packet > most_packet) continue;
        microphone.modes[microphone.mode_count] = mode;
        microphone.mode_count += 1;
    }
}

/// The pipes set for a mode's setting - its endpoint, its packets and
/// their interval - and what a transfer of it holds noted.
fn setPipes(microphone: *Microphone, mode: stream.InputMode) void {
    const setting = mode.setting;
    const interval_ms = stream.packetMs(setting, microphone.high_speed) orelse 1;
    microphone.setting = setting;
    microphone.rate = mode.rate;
    microphone.packets = @max(@min(transfer_ms / interval_ms, most_packets), 1);
    microphone.room = setting.max_packet;
    microphone.lost = stream.lostFrames(mode.rate, interval_ms);
    for (microphone.pipes) |pipe| {
        const io = &pipe.io;
        io.endpoint = setting.endpoint;
        io.max_packet = @intCast(setting.max_packet);
        io.iso_packet = setting.max_packet;
        io.interval = @intCast(interval_ms);
        io.binterval = setting.interval;
    }
}

/// A transfer's packets asked for in its list, each with a packet's
/// room: its pipe on the bus.
fn send(microphone: *Microphone, n: u32) void {
    const io = &microphone.pipes[n].io;
    for (microphone.lists[n][0..microphone.packets]) |*packet| packet.* = .{ .length = @intCast(microphone.room) };
    io.std.data = &microphone.data[n];
    io.std.length = microphone.packets * microphone.room;
    io.std.actual = 0;
    io.iso_list = &microphone.lists[n];
    io.iso_count = @intCast(microphone.packets);
    @atomicStore(u8, &microphone.out[n], 1, .release);
    microphone.base.sys_base.SendIO(&io.std.req);
}

/// One packet asked for in the first mode's setting and waited for:
/// whether the bus's controller has isochronous transfers.
fn probe(microphone: *Microphone) bool {
    const sys = microphone.base.sys_base;
    const port = sys.CreateMsgPort() orelse return false;
    defer sys.DeleteMsgPort(port);
    const mode = microphone.modes[0];
    if (!uac.setInterface(microphone.base, microphone.device, microphone.interface, mode.setting.alternate)) return false;
    defer _ = uac.setInterface(microphone.base, microphone.device, microphone.interface, 0);
    setPipes(microphone, mode);
    const io = &microphone.pipes[0].io;
    microphone.lists[0][0] = .{ .length = @intCast(microphone.room) };
    io.std.req.message.reply_port = port;
    io.std.data = &microphone.data[0];
    io.std.length = microphone.room;
    io.std.actual = 0;
    io.iso_list = &microphone.lists[0];
    io.iso_count = 1;
    const answer = sys.DoIO(&io.std.req);
    io.std.req.message.reply_port = &microphone.port;
    return answer != exec.IOERR_NOCMD;
}

fn closePipes(microphone: *Microphone, count: usize) void {
    for (microphone.pipes[0..count]) |pipe| microphone.base.usb_base.?.CloseUSBPipe(pipe);
}

/// What the descriptors say of a way in, put into a cleared `microphone`:
/// its device and interface, its modes, its feature unit, its name -
/// the device's product. False for an interface with no mode its pipes
/// can carry.
pub fn prepare(microphone: *Microphone, base: *uac.Base, device: *usb.USBDevice, interface: u8, config: []const u8) bool {
    microphone.base = base;
    microphone.device = device;
    microphone.interface = interface;
    microphone.high_speed = device.speed == usbhc.USB_SPEED_HIGH or device.speed == usbhc.USB_SPEED_SUPER;
    microphone.port = .{ .flags = exec.PA_IGNORE };
    microphone.port.msg_list.init(.message);
    microphone.unbind_signal = -1;
    findModes(microphone, config);
    if (microphone.mode_count == 0) return false;
    microphone.feature = stream.findInputFeature(config, interface, microphone.modes[0].setting.terminal);
    const product = device.product orelse "USB microphone";
    var at: usize = 0;
    while (product[at] != 0 and at < microphone.name.len - 1) : (at += 1) microphone.name[at] = product[at];
    microphone.name[at] = 0;
    return true;
}

/// A prepared microphone's source made: on rta.library's list at its
/// priority, by its name, its modes filled in by `createSource`. Null
/// when the library would not make it.
pub fn makeSource(microphone: *Microphone) ?*rta.AudioSource {
    const source_tags = [_]TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr(&microphone.name) },
        .{ .tag = rta.tags.RTAA_Priority, .data = priority },
        .{ .tag = UAC_Microphone, .data = @intFromPtr(microphone) },
        .{},
    };
    return microphone.base.rta_base.?.CreateSourceTagList(uac.DRIVER_NAME, &source_tags);
}

/// A streaming interface with a setting to record from: its pipes
/// opened, the controller asked whether it can, and its source made.
/// False for one with none, or that cannot be had.
pub fn bind(base: *uac.Base, binding: *usb.USBBinding, config: []const u8) bool {
    const sys = base.sys_base;
    const ub = base.usb_base.?;
    const rb = base.rta_base.?;
    const device = binding.device.?;
    // Cleared in place: the buffers are no stack's.
    const memory = sys.AllocMem(@sizeOf(Microphone), exec.MEMF_CLEAR) orelse return false;
    const microphone: *Microphone = @ptrCast(@alignCast(memory));
    if (!prepare(microphone, base, device, binding.interface.?.interface_number, config)) {
        sys.FreeMem(memory, @sizeOf(Microphone));
        return false;
    }

    var opened: usize = 0;
    while (opened < transfers) : (opened += 1) {
        microphone.pipes[opened] = ub.OpenUSBPipe(device, microphone.modes[0].setting.endpoint, &microphone.port) orelse break;
    }
    if (opened < transfers or !probe(microphone)) {
        if (opened == transfers) exec.kprintf(sys, "%s: the bus has no isochronous transfers\n", .{uac.DEVICE_NAME});
        closePipes(microphone, opened);
        sys.FreeMem(memory, @sizeOf(Microphone));
        return false;
    }
    microphone.range = uac.readRange(base, device, microphone.feature);
    if (makeSource(microphone) == null) {
        exec.kprintf(sys, "%s: no source: %s\n", .{ uac.DEVICE_NAME, rb.RtaErrorText(rb.RtaLastError()) });
        closePipes(microphone, transfers);
        sys.FreeMem(memory, @sizeOf(Microphone));
        return false;
    }
    binding.driver_data = microphone;
    binding.unit = uac.microphone_unit;
    return true;
}

/// A way in gone: its transfers taken back, its source deleted - once
/// whatever records from it has stopped, which is waited for - its pipes
/// closed.
pub fn unbind(base: *uac.Base, binding: *usb.USBBinding) void {
    const sys = base.sys_base;
    const raw = binding.driver_data orelse return;
    const microphone: *Microphone = @ptrCast(@alignCast(raw));
    @atomicStore(u8, &microphone.leaving, 1, .release);
    for (microphone.pipes, 0..) |pipe, n| {
        if (@atomicLoad(u8, &microphone.out[n], .acquire) != 0) _ = sys.AbortIO(&pipe.io.std.req);
    }
    if (microphone.source) |source| {
        const signal = sys.AllocSignal(-1);
        if (signal >= 0) {
            microphone.unbind_signal = @intCast(signal);
            microphone.unbinder = sys.FindTask(null);
        }
        base.rta_base.?.DeleteSource(source);
        if (signal >= 0) {
            _ = sys.Wait(@as(u32, 1) << @intCast(signal));
            sys.FreeSignal(signal);
        }
    }
    closePipes(microphone, transfers);
    sys.FreeMem(microphone, @sizeOf(Microphone));
    binding.driver_data = null;
}

// --- the source -------------------------------------------------------------------

/// The source of the microphone its tags name: a mode for each rate, the
/// first the default; its ring.
pub fn createSource(made_by: *rta.RtaDriver, source: *rta.AudioSource, tag_list: ?[*]const TagItem) callconv(.c) i32 {
    const base: *uac.Base = @alignCast(@fieldParentPtr("driver", made_by));
    const named: ?*Microphone = @ptrFromInt(base.utility_base.?.GetTagData(UAC_Microphone, 0, tag_list));
    const microphone = named orelse return err.RTAERR_BAD_TAGS;
    const held: **Microphone = @ptrCast(@alignCast(source.instance.?));
    held.* = microphone;
    for (microphone.modes[0..microphone.mode_count], 0..) |mode, n| {
        const setting = mode.setting;
        stream.modeName(&microphone.mode_names[n], mode.rate, setting.channels);
        microphone.rta_modes[n] = .{
            .node = .{ .name = @ptrCast(&microphone.mode_names[n]) },
            .id = @intCast(n),
            .rate = mode.rate,
            .bits = setting.bits,
            .channels = setting.channels,
            .sides = if (setting.channels == 1) rta.sinks.AUDIOSIDES_MONO else rta.AUDIOSIDES_LEFT_FIRST,
            .flags = if (n == 0) rta.sinks.AUDIOMF_DEFAULT else 0,
        };
        base.sys_base.AddTail(&source.modes, &microphone.rta_modes[n].node);
    }
    source.ops = &ops;
    source.buffer_frames = buffer_frames;
    source.buffers = ring_buffers;
    microphone.source = source;
    return err.RTAERR_OK;
}

/// The source gone: the unbind, if it waits, told.
fn destroy(source: *rta.AudioSource) callconv(.c) void {
    const microphone = microphoneOf(source);
    microphone.source = null;
    if (microphone.unbinder) |task| {
        microphone.base.sys_base.Signal(task, @as(u32, 1) << @intCast(microphone.unbind_signal));
    }
}

/// The feature unit unmuted and set to 0 dB - within its range, where
/// that is known - on every channel that has a mute or a volume.
fn setGain(microphone: *Microphone) void {
    const feature = microphone.feature orelse return;
    const level: i16 = if (microphone.range) |range| @min(@max(0, range.min), range.max) else 0;
    const volume: u16 = @bitCast(level);
    const to_unit = d.USB_DIR_OUT | d.USB_TYPE_CLASS | d.USB_RECIP_INTERFACE;
    const index = @as(u16, feature.unit) << 8 | feature.interface;
    var channels = feature.mutes | feature.volumes;
    while (channels != 0) : (channels &= channels - 1) {
        const channel: u16 = @ctz(channels);
        const bit = @as(u32, 1) << @intCast(channel);
        if (feature.mutes & bit != 0) {
            var mute: [1]u8 = .{0};
            _ = uac.control(microphone.base, microphone.device, to_unit, d.UAC_SET_CUR, @as(u16, d.UAC_FU_MUTE) << 8 | channel, index, &mute, 1);
        }
        if (feature.volumes & bit != 0) {
            var value: [2]u8 = .{ @truncate(volume), @truncate(volume >> 8) };
            _ = uac.control(microphone.base, microphone.device, to_unit, d.UAC_SET_CUR, @as(u16, d.UAC_FU_VOLUME) << 8 | channel, index, &value, 2);
        }
    }
}

fn start(source: *rta.AudioSource, mode: *const rta.AudioMode, task: *exec.Task, signal_mask: u32) callconv(.c) i32 {
    const microphone = microphoneOf(source);
    if (signal_mask == 0) return err.RTAERR_BAD_ARG;
    if (@atomicLoad(u8, &microphone.leaving, .acquire) != 0) return err.RTAERR_NO_INPUT;
    if (mode.id >= microphone.mode_count) return err.RTAERR_BAD_MODE;
    const chosen = microphone.modes[mode.id];
    const setting = chosen.setting;
    if (!uac.setInterface(microphone.base, microphone.device, microphone.interface, setting.alternate)) return err.RTAERR_NO_INPUT;
    setPipes(microphone, chosen);
    if (setting.rate_control) uac.setRate(microphone.base, microphone.device, setting.endpoint, chosen.rate);
    setGain(microphone);
    microphone.ring = .{ .samples = &microphone.samples, .frames = buffer_frames, .buffers = ring_buffers };
    microphone.cursor = .{};
    microphone.next = 0;
    microphone.waiting = 0;
    microphone.first = 1;
    microphone.recorder = task;
    microphone.record_mask = signal_mask;
    microphone.port.sig_bit = @intCast(@ctz(signal_mask));
    microphone.port.sig_task = task;
    microphone.port.flags = exec.PA_SIGNAL;
    var n: u32 = 0;
    while (n < transfers) : (n += 1) send(microphone, n);
    return err.RTAERR_OK;
}

/// Every transfer taken back, what was not gathered let go, and the
/// interface in its empty setting again - unless the device is going.
fn stop(source: *rta.AudioSource) callconv(.c) void {
    const microphone = microphoneOf(source);
    const sys = microphone.base.sys_base;
    for (microphone.pipes, 0..) |pipe, n| {
        if (@atomicLoad(u8, &microphone.out[n], .acquire) == 0) continue;
        _ = sys.AbortIO(&pipe.io.std.req);
        _ = sys.WaitIO(&pipe.io.std.req);
        @atomicStore(u8, &microphone.out[n], 0, .release);
    }
    microphone.port.flags = exec.PA_IGNORE;
    microphone.recorder = null;
    microphone.waiting = 0;
    microphone.cursor = .{};
    microphone.ring.restart();
    if (@atomicLoad(u8, &microphone.leaving, .acquire) == 0) _ = uac.setInterface(microphone.base, microphone.device, microphone.interface, 0);
}

/// The transfers that came back gathered into the ring, in order, each
/// sent again once used up; the buffer filled last, or null for none.
/// None come from a transfer taken back or from a device that has gone.
fn buffer(source: *rta.AudioSource) callconv(.c) ?[*]const i16 {
    const microphone = microphoneOf(source);
    const sys = microphone.base.sys_base;
    while (sys.GetMsg(&microphone.port)) |message| {
        const n = for (microphone.pipes, 0..) |pipe, at| {
            if (message == &pipe.io.std.req.message) break @as(u32, @intCast(at));
        } else continue;
        @atomicStore(u8, &microphone.out[n], 0, .release);
        const answer = microphone.pipes[n].io.std.req.err;
        if (answer == usbhc.UHIOERR_DETACHED or answer == exec.IOERR_ABORTED) continue;
        if (@atomicLoad(u8, &microphone.leaving, .acquire) != 0) continue;
        // A transfer that failed as a whole brought nothing.
        if (answer != 0) {
            for (microphone.lists[n][0..microphone.packets]) |*packet| {
                if (packet.status == 0) packet.status = answer;
            }
        }
        microphone.back[(microphone.next + microphone.waiting) % transfers] = @intCast(n);
        microphone.waiting += 1;
    }
    while (microphone.waiting > 0) {
        const n = microphone.back[microphone.next];
        const io = &microphone.pipes[n].io;
        if (!microphone.cursor.begun) {
            const first = microphone.first != 0;
            microphone.first = 0;
            if (io.iso_lost != 0 or (io.iso_gap != 0 and !first)) source.overruns +%= 1;
            stream.begin(&microphone.cursor, microphone.rate, io.iso_gap, first);
        }
        const transfer = stream.Transfer{
            .packets = microphone.lists[n][0..microphone.packets],
            .data = microphone.data[n][0 .. microphone.packets * microphone.room],
            .room = microphone.room,
        };
        if (!stream.gather(microphone.setting, transfer, microphone.lost, &microphone.cursor, &microphone.ring)) break;
        microphone.cursor = .{};
        microphone.next = (microphone.next + 1) % transfers;
        microphone.waiting -= 1;
        if (@atomicLoad(u8, &microphone.leaving, .acquire) == 0) send(microphone, n);
    }
    const filled = microphone.ring.take() orelse return null;
    // Frames still to gather: the task woken again for them.
    if (microphone.waiting > 0) {
        if (microphone.recorder) |task| sys.Signal(task, microphone.record_mask);
    }
    return filled;
}

const ops = rta.AudioSourceOps{
    .destroy = &destroy,
    .start = &start,
    .stop = &stop,
    .buffer = &buffer,
};
