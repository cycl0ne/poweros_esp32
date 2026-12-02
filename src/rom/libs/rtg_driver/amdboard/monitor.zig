// SPDX-License-Identifier: MPL-2.0
//! A board's connector, and what is on it.
//!
//! Each board is on a connector the video BIOS lists; the lit board's is
//! the one whose PHY drives the link the firmware lit (`sound.litLink`: a
//! link's back end and the PHY it drives are the same number). A
//! connector's DDC line and hot-plug line are where the BIOS's table of
//! GPIO pins puts its pins, held against the engine's own GPIO registers
//! (`i2c.lineOf`, `hpd.lineOf`). It is called by its kind, numbered where
//! the BIOS lists more than one of that kind (`label`): "DP 1", "HDMI",
//! "DP 2".
//!
//! What is on it: whether its hot-plug line senses a monitor, and that
//! monitor's EDID, read over its DDC line by the engine's I2C engine for
//! an HDMI or DVI connector (`i2c.zig`), by I2C over the line's AUX
//! channel for a DisplayPort one (`aux.zig`) - there after the sink's
//! capabilities, and only where they read. A DisplayPort socket's pins
//! are sensed first: where an adaptor for HDMI or DVI (dual mode) pulls
//! its clock pin up, the monitor behind it is read over the DDC line by
//! the I2C engine, as on an HDMI connector, and the adaptor's own bytes
//! say what it is (`adaptorOf`). The board keeps the adaptor its last
//! look found (`Connector.adaptor`): the link through it is TMDS
//! (`carriesTmds`), and the monitor behind it speaks over the DDC line
//! (`readsOverI2c`). A connector without a hot-plug line is taken to have
//! a monitor where an EDID reads. The board's `detect` and
//! RTGCTRL_AMD_EDID both ask here, one at a time.

const std = @import("std");
const sdk = @import("sdk");
const amdgpu = sdk.resources.amdgpu;
const rtg = sdk.rtg;
const tags = rtg.tags;
const err = rtg.errors;
const dcn = @import("dcn.zig");
const hpd = @import("hpd.zig");
const i2c = @import("i2c.zig");
const aux = @import("aux.zig");
const sound = @import("sound.zig");

/// A line a connector does not have.
pub const no_line: u32 = 0xFF;

/// A connector, as the board keeps it: where the BIOS lists it, its kind
/// and its lines; and on a DisplayPort socket the adaptor for HDMI or DVI
/// the board's last look found on it (`detect`) - none for a sink, or
/// where nothing is plugged in.
pub const Connector = struct {
    found: bool = false,
    index: u32 = 0,
    kind: u32 = amdgpu.GPUCONNECTOR_OTHER,
    ddc_line: u32 = no_line,
    hpd_line: u32 = no_line,
    adaptor: Adaptor = .{},
    /// The PHY that drives it, and whether it is a USB-C socket, as the
    /// BIOS says (GPUConnector).
    phy: u32 = amdgpu.GPULINE_NONE,
    usb_c: bool = false,
    /// The fastest its lanes are wired for, in Mbit/s, as the BIOS says
    /// (GPUConnector); 0 where it says nothing.
    most_mbps: u32 = 0,
    /// The lanes its socket leaves DisplayPort, as the board's last look
    /// found: four, or two on a USB-C socket that USB shares; and on a
    /// USB-C socket, whether that look found a monitor sensed with the
    /// socket not in DisplayPort's alternate mode, in which `detect` reads
    /// nothing from it. The board sets both before `detect`.
    most_lanes: u8 = 4,
    dp_off: bool = false,
    /// A DisplayPort sink's capabilities (DPCD 000h-00Fh) and those of
    /// the repeaters on its cable (F0000h-F0009h) as `detect` last read
    /// them - all 0 where they did not read, or there are none.
    receiver: [aux.receiver_caps_bytes]u8 = @splat(0),
    repeaters: [aux.repeater_caps_bytes]u8 = @splat(0),
};

/// Connector `index` as the BIOS lists it, with its lines: not found
/// past the last.
pub fn connector(engine: dcn.Engine, index: u32) Connector {
    var listed: amdgpu.GPUConnector = .{};
    if (!engine.gpu.GetGPUConnector(index, &listed)) return .{};
    return .{
        .found = true,
        .index = index,
        .kind = listed.kind,
        .ddc_line = i2c.lineOf(engine, listed) orelse no_line,
        .hpd_line = hpd.lineOf(engine, listed) orelse no_line,
        .phy = listed.phy,
        .usb_c = listed.usb_c != 0,
        .most_mbps = listed.most_mbps,
    };
}

/// What connector `on` is called on the machine (`label`), from the kinds
/// of every connector the BIOS lists; null for one it does not list.
pub fn labelOf(engine: dcn.Engine, on: Connector) ?[*:0]const u8 {
    if (!on.found) return null;
    var kinds: [amdgpu.GPUCONNECTORS_MAX]u32 = undefined;
    var count: u32 = 0;
    while (count < amdgpu.GPUCONNECTORS_MAX) : (count += 1) {
        var listed: amdgpu.GPUConnector = .{};
        if (!engine.gpu.GetGPUConnector(count, &listed)) break;
        kinds[count] = listed.kind;
    }
    if (on.index >= count) return null;
    return label(kinds[0..count], on.index);
}

/// What the connector at `index` of `kinds` - the kind of each connector
/// the BIOS lists, in its order - is called (`RtgBoardSpec.label`): its
/// kind, numbered among the connectors of that kind where the BIOS lists
/// more than one ("DP 2").
pub fn label(kinds: []const u32, index: u32) [*:0]const u8 {
    const kind = kinds[index];
    var of_kind: u32 = 0;
    var before: u32 = 0;
    for (kinds, 0..) |each, at| {
        if (each != kind) continue;
        of_kind += 1;
        if (at < index) before += 1;
    }
    const names = switch (kind) {
        amdgpu.GPUCONNECTOR_DVI => &dvi_labels,
        amdgpu.GPUCONNECTOR_HDMI => &hdmi_labels,
        amdgpu.GPUCONNECTOR_DISPLAYPORT => &dp_labels,
        amdgpu.GPUCONNECTOR_EDP => &edp_labels,
        amdgpu.GPUCONNECTOR_USBC => &usbc_labels,
        else => &other_labels,
    };
    if (of_kind < 2) return names[0];
    return names[@min(before + 1, names.len - 1)];
}

/// A kind's labels: alone, then numbered from 1, for as many connectors
/// as the BIOS lists.
fn labelsOf(comptime kind: []const u8) [amdgpu.GPUCONNECTORS_MAX + 1][*:0]const u8 {
    comptime var labels: [amdgpu.GPUCONNECTORS_MAX + 1][*:0]const u8 = undefined;
    labels[0] = std.fmt.comptimePrint("{s}", .{kind});
    inline for (1..labels.len) |number| labels[number] = std.fmt.comptimePrint("{s} {d}", .{ kind, number });
    return labels;
}

const dvi_labels = labelsOf("DVI");
const hdmi_labels = labelsOf("HDMI");
const dp_labels = labelsOf("DP");
const edp_labels = labelsOf("eDP");
const usbc_labels = labelsOf("USB-C");
const other_labels = labelsOf("Output");

/// The lit board's connector: the one whose PHY drives the lit link.
pub fn boards(engine: dcn.Engine) Connector {
    const link = sound.litLink(engine) orelse return .{};
    var index: u32 = 0;
    while (index < amdgpu.GPUCONNECTORS_MAX) : (index += 1) {
        var listed: amdgpu.GPUConnector = .{};
        if (!engine.gpu.GetGPUConnector(index, &listed)) break;
        if (listed.phy == link) return connector(engine, index);
    }
    return .{};
}

/// Whether the connector's monitor speaks over I2C on its DDC line: an
/// HDMI or DVI one, or one behind an adaptor on a DisplayPort socket, on
/// a line with the engine.
pub fn readsOverI2c(on: Connector) bool {
    if (on.ddc_line == no_line) return false;
    if (on.kind == amdgpu.GPUCONNECTOR_DISPLAYPORT) return on.adaptor.kind != tags.RTG_AMD_ADAPTOR_NONE;
    return on.kind == amdgpu.GPUCONNECTOR_HDMI or on.kind == amdgpu.GPUCONNECTOR_DVI;
}

/// Whether the connector's link is TMDS - HDMI or DVI - as the pipe
/// drives it: an HDMI or DVI connector, or a DisplayPort socket an
/// adaptor is on.
pub fn carriesTmds(on: Connector) bool {
    return switch (on.kind) {
        amdgpu.GPUCONNECTOR_HDMI, amdgpu.GPUCONNECTOR_DVI => true,
        amdgpu.GPUCONNECTOR_DISPLAYPORT => on.adaptor.kind != tags.RTG_AMD_ADAPTOR_NONE,
        else => false,
    };
}

/// Whether the connector's monitor speaks over its AUX channel: a
/// DisplayPort one, on a line with an AUX engine.
pub fn readsOverAux(on: Connector) bool {
    if (on.ddc_line == no_line or on.ddc_line >= aux.lines) return false;
    return on.kind == amdgpu.GPUCONNECTOR_DISPLAYPORT;
}

/// The EDID of the connector's monitor into `into`: the bytes read, by
/// whichever way it speaks - over the DDC line behind an adaptor the
/// connector holds, over the AUX channel from a DisplayPort sink; 0 for a
/// connector that speaks neither.
fn readEdid(engine: dcn.Engine, on: *Connector, into: []u8) u32 {
    if (readsOverI2c(on.*)) return i2c.readEdid(engine, on.ddc_line, into).bytes;
    if (readsOverAux(on.*)) {
        var caps: aux.Capabilities = .{};
        const read = readOverAux(engine, on.*, &caps, into);
        if (aux.went(caps.reply)) {
            on.receiver = caps.receiver;
            on.repeaters = caps.repeaters;
        }
        return read.bytes;
    }
    return 0;
}

/// The adaptor on the connector (`adaptorOf`), where it is a DisplayPort
/// socket whose clock pin is pulled up; none on any other connector, and
/// where the pin is held low - a DisplayPort sink, or nothing.
pub fn adaptorOn(engine: dcn.Engine, on: Connector) Adaptor {
    if (!readsOverAux(on) or i2c.clockHeldLow(engine, on.ddc_line)) return .{};
    var own: [i2c.adaptor_bytes]u8 = @splat(0);
    return adaptorOf(&own, i2c.readAdaptor(engine, on.ddc_line, &own));
}

/// What an adaptor on a DisplayPort socket is, and the fastest TMDS
/// clock it takes in kHz.
pub const Adaptor = struct {
    kind: u32 = tags.RTG_AMD_ADAPTOR_NONE,
    khz: u32 = 0,
};

/// The name an adaptor for HDMI gives in its first 16 bytes, and its
/// end; a type 2 adaptor's mark at 16 and its fastest TMDS clock at 29,
/// in steps of 2.5 MHz, from 25 to 600 MHz; the clocks of one that names
/// none and of one for HDMI that gives no clock of its own.
const adaptor_name = "DP-HDMI ADAPTOR";
const adaptor_name_end = 0x04;
const adaptor_type2_at = 0x10;
const adaptor_type2_mark = 0xA0;
const adaptor_clock_at = 0x1D;
const adaptor_least_mhz = 25;
const adaptor_most_mhz = 600;
const dvi_adaptor_khz = 165_000;
const hdmi_adaptor_khz = 340_000;

/// What an adaptor's 32 bytes say it is - `answered` false where nothing
/// answered at its place, an adaptor for DVI. A type 2 adaptor gives its
/// fastest clock, and is one for DVI where the clock is past the range;
/// one for HDMI names itself, its fourth letter not held to it, and a
/// type 1 adaptor is held only to the name's end. One for HDMI is good
/// for 340 MHz where it gives no clock, one for DVI for 165.
pub fn adaptorOf(bytes: *const [i2c.adaptor_bytes]u8, answered: bool) Adaptor {
    if (!answered) return .{ .kind = tags.RTG_AMD_ADAPTOR_DVI, .khz = dvi_adaptor_khz };
    const type2 = bytes[adaptor_type2_at] == adaptor_type2_mark;
    var named = bytes[adaptor_name.len] == adaptor_name_end;
    if (type2) {
        for (adaptor_name, 0..) |letter, index| {
            if (index != 3 and bytes[index] != letter) named = false;
        }
    }
    const khz: u32 = if (named) hdmi_adaptor_khz else dvi_adaptor_khz;
    const kind = if (named) tags.RTG_AMD_ADAPTOR_HDMI else tags.RTG_AMD_ADAPTOR_HDMI_UNNAMED;
    if (!type2) return .{ .kind = kind, .khz = khz };
    const steps: u32 = bytes[adaptor_clock_at];
    const mhz = steps * 2 + steps / 2;
    if (mhz < adaptor_least_mhz or mhz > adaptor_most_mhz) return .{ .kind = tags.RTG_AMD_ADAPTOR_DVI, .khz = khz };
    return .{ .kind = kind, .khz = mhz * 1000 };
}

/// A DisplayPort sink's capabilities into `caps`, then its EDID into
/// `into` where they read; else no bytes, and their read's last reply.
fn readOverAux(engine: dcn.Engine, on: Connector, caps: *aux.Capabilities, into: []u8) aux.Edid {
    aux.readCapabilities(engine, on.ddc_line, caps);
    if (!aux.went(caps.reply)) return .{ .reply = caps.reply };
    return aux.readEdid(engine, on.ddc_line, into);
}

/// Whether a monitor is on the connector, as its hot-plug line senses
/// it; null for a connector without one.
pub fn present(engine: dcn.Engine, on: Connector) ?bool {
    if (on.hpd_line == no_line) return null;
    return hpd.senses(engine, on.hpd_line);
}

/// The board's `detect`: whether a monitor is on the connector, and its
/// EDID into the library's buffer; the adaptor on a DisplayPort socket
/// kept in `on`, none where nothing is sensed, and a DisplayPort sink's
/// capabilities and its repeaters', read before its EDID. Nothing is on
/// a USB-C socket the board found out of DisplayPort's mode
/// (`Connector.dp_off`) yet. A monitor the line senses that cannot be
/// read yet - on such a socket, or one whose EDID does not answer - has
/// the library look again a while later (`RtgDetect.again`).
/// RTGERR_NOT_SUPPORTED where the board has no connector the BIOS lists.
pub fn detect(engine: dcn.Engine, on: *Connector, into: *rtg.modes.RtgDetect) i32 {
    if (!on.found) return err.RTGERR_NOT_SUPPORTED;
    into.edid_size = 0;
    into.present = 0;
    into.again = 0;
    on.adaptor = .{};
    on.receiver = @splat(0);
    on.repeaters = @splat(0);
    const sensed = present(engine, on.*);
    if (sensed == false) return err.RTGERR_OK;
    // A USB-C socket that senses its monitor before it is in
    // DisplayPort's mode: nothing on it yet, and looked at again.
    if (on.dp_off) {
        into.again = 1;
        return err.RTGERR_OK;
    }
    on.adaptor = adaptorOn(engine, on.*);
    if (!readsOverI2c(on.*) and !readsOverAux(on.*)) {
        into.present = @intFromBool(sensed == true);
        return err.RTGERR_OK;
    }
    if (into.edid_max < i2c.block_bytes) {
        into.present = @intFromBool(sensed == true);
        return err.RTGERR_OK;
    }
    const bytes = readEdid(engine, on, into.edid[0..into.edid_max]);
    into.edid_size = bytes;
    into.present = @intFromBool(sensed == true or bytes != 0);
    // A monitor sensed whose EDID does not answer yet - one that raises
    // its hot-plug line before it reads - looked at again.
    into.again = @intFromBool(sensed == true and bytes == 0);
    return err.RTGERR_OK;
}

/// RTGCTRL_AMD_EDID: the connector the asker names - or the board's own,
/// `boards_own` - read as `detect` reads it, into `into`.
pub fn edid(engine: dcn.Engine, boards_own: Connector, into: *tags.RtgAmdEdid) i32 {
    const on = if (into.connector == tags.RTG_AMD_BOARDS_CONNECTOR) boards_own else connector(engine, into.connector);
    if (!on.found) return err.RTGERR_BAD_ARG;
    into.kind = on.kind;
    into.ddc_line = on.ddc_line;
    into.hpd_line = on.hpd_line;
    into.present = @intFromBool(present(engine, on) == true);
    into.bytes = 0;
    into.adaptor = tags.RTG_AMD_ADAPTOR_NONE;
    const adaptor = adaptorOn(engine, on);
    if (adaptor.kind != tags.RTG_AMD_ADAPTOR_NONE) {
        into.adaptor = adaptor.kind;
        into.adaptor_khz = adaptor.khz;
        return readOverI2c(engine, on, into);
    }
    if (readsOverAux(on)) {
        aux.read(engine, on.ddc_line, into.found[0..4]);
        var caps: aux.Capabilities = .{};
        const read = readOverAux(engine, on, &caps, &into.edid);
        aux.read(engine, on.ddc_line, into.after[0..4]);
        into.bytes = read.bytes;
        into.result = read.reply.result;
        into.answer = read.reply.answer;
        into.receiver_caps = caps.receiver;
        into.repeater_caps = caps.repeaters;
        into.caps_result = caps.reply.result;
        into.caps_answer = caps.reply.answer;
        into.caps_tries = caps.tries;
        into.caps_ms = @intCast(@min(caps.us / 1000, 0xffff_ffff));
        return err.RTGERR_OK;
    }
    if (!readsOverI2c(on)) return err.RTGERR_NOT_SUPPORTED;
    return readOverI2c(engine, on, into);
}

/// The monitor on the connector's DDC line read by the I2C engine into
/// `into`, with the engine's registers before and after.
fn readOverI2c(engine: dcn.Engine, on: Connector, into: *tags.RtgAmdEdid) i32 {
    i2c.read(engine, on.ddc_line, &into.found);
    const read = i2c.readEdid(engine, on.ddc_line, &into.edid);
    i2c.read(engine, on.ddc_line, &into.after);
    into.bytes = read.bytes;
    into.result = @intFromEnum(read.result);
    return err.RTGERR_OK;
}

test "a connector is called by its kind, numbered where the BIOS lists more than one of it" {
    const testing = std.testing;
    // The NucBox K6's: two DisplayPort connectors and an HDMI one.
    const box = [_]u32{ amdgpu.GPUCONNECTOR_DISPLAYPORT, amdgpu.GPUCONNECTOR_HDMI, amdgpu.GPUCONNECTOR_DISPLAYPORT };
    try testing.expectEqualStrings("DP 1", std.mem.span(label(&box, 0)));
    try testing.expectEqualStrings("HDMI", std.mem.span(label(&box, 1)));
    try testing.expectEqualStrings("DP 2", std.mem.span(label(&box, 2)));
    const laptop = [_]u32{ amdgpu.GPUCONNECTOR_EDP, amdgpu.GPUCONNECTOR_USBC, amdgpu.GPUCONNECTOR_USBC, amdgpu.GPUCONNECTOR_OTHER };
    try testing.expectEqualStrings("eDP", std.mem.span(label(&laptop, 0)));
    try testing.expectEqualStrings("USB-C 1", std.mem.span(label(&laptop, 1)));
    try testing.expectEqualStrings("USB-C 2", std.mem.span(label(&laptop, 2)));
    try testing.expectEqualStrings("Output", std.mem.span(label(&laptop, 3)));
}

test "a DisplayPort socket's link is TMDS, and its monitor read over the DDC line, through an adaptor" {
    const testing = std.testing;
    var socket: Connector = .{ .found = true, .kind = amdgpu.GPUCONNECTOR_DISPLAYPORT, .ddc_line = 1 };
    try testing.expect(!carriesTmds(socket));
    try testing.expect(!readsOverI2c(socket));
    try testing.expect(readsOverAux(socket));
    socket.adaptor = .{ .kind = tags.RTG_AMD_ADAPTOR_DVI, .khz = 165_000 };
    try testing.expect(carriesTmds(socket));
    try testing.expect(readsOverI2c(socket));
    // HDMI and DVI connectors are TMDS whatever is on them; others never.
    try testing.expect(carriesTmds(.{ .found = true, .kind = amdgpu.GPUCONNECTOR_HDMI, .ddc_line = 2 }));
    try testing.expect(carriesTmds(.{ .found = true, .kind = amdgpu.GPUCONNECTOR_DVI }));
    try testing.expect(!carriesTmds(.{ .found = true, .kind = amdgpu.GPUCONNECTOR_USBC, .adaptor = socket.adaptor }));
    // An adaptor on a socket without a DDC line the engine reaches is
    // still TMDS, but its monitor is not read over I2C.
    socket.ddc_line = no_line;
    try testing.expect(carriesTmds(socket));
    try testing.expect(!readsOverI2c(socket));
}

test "an adaptor's bytes say what it is" {
    const testing = @import("std").testing;
    var own: [i2c.adaptor_bytes]u8 = @splat(0);
    // Nothing at its place: DVI, 165 MHz.
    try testing.expectEqual(Adaptor{ .kind = tags.RTG_AMD_ADAPTOR_DVI, .khz = 165_000 }, adaptorOf(&own, false));
    // A type 1 adaptor for HDMI, named: 340 MHz; without the name's end, unnamed at 165.
    @memcpy(own[0..adaptor_name.len], adaptor_name);
    own[adaptor_name.len] = adaptor_name_end;
    try testing.expectEqual(Adaptor{ .kind = tags.RTG_AMD_ADAPTOR_HDMI, .khz = 340_000 }, adaptorOf(&own, true));
    own[adaptor_name.len] = 0;
    try testing.expectEqual(Adaptor{ .kind = tags.RTG_AMD_ADAPTOR_HDMI_UNNAMED, .khz = 165_000 }, adaptorOf(&own, true));
    // A type 2 adaptor gives its clock: 120 steps are 300 MHz; its
    // fourth letter is not held to the name, the others are.
    own[adaptor_name.len] = adaptor_name_end;
    own[adaptor_type2_at] = adaptor_type2_mark;
    own[adaptor_clock_at] = 120;
    own[3] = 'X';
    try testing.expectEqual(Adaptor{ .kind = tags.RTG_AMD_ADAPTOR_HDMI, .khz = 300_000 }, adaptorOf(&own, true));
    own[4] = 'X';
    try testing.expectEqual(Adaptor{ .kind = tags.RTG_AMD_ADAPTOR_HDMI_UNNAMED, .khz = 300_000 }, adaptorOf(&own, true));
    // A clock past 600 MHz or under 25: an adaptor for DVI.
    own[adaptor_clock_at] = 250;
    try testing.expectEqual(tags.RTG_AMD_ADAPTOR_DVI, adaptorOf(&own, true).kind);
    own[adaptor_clock_at] = 9;
    try testing.expectEqual(tags.RTG_AMD_ADAPTOR_DVI, adaptorOf(&own, true).kind);
}

/// Whether `timings` are those the pipe is scanning: its picture, and a
/// line and a frame as long as its own.
pub fn isLit(engine: dcn.Engine, timings: rtg.RtgTimings) bool {
    return sameTiming(engine.width, engine.height, engine.h_total, engine.v_total, timings);
}

/// The timing generator holds a line's and a frame's length less one.
fn sameTiming(width: u32, height: u32, h_total_less_one: u32, v_total_less_one: u32, timings: rtg.RtgTimings) bool {
    if (timings.flags & rtg.modes.RTGTM_INTERLACED != 0) return false;
    if (timings.h_active != width or timings.v_active != height) return false;
    const h_total = timings.h_active + timings.h_front + timings.h_sync + timings.h_back;
    const v_total = timings.v_active + timings.v_front + timings.v_sync + timings.v_back;
    return h_total == h_total_less_one + 1 and v_total == v_total_less_one + 1;
}

test "the lit timing is the one with the pipe's picture, line and frame" {
    const testing = @import("std").testing;
    // The box's monitor's own 2560x1440, as its EDID names it.
    const own: rtg.RtgTimings = .{
        .pixel_clock_hz = 241_500_000,
        .h_active = 2560,
        .h_front = 48,
        .h_sync = 32,
        .h_back = 80,
        .v_active = 1440,
        .v_front = 3,
        .v_sync = 5,
        .v_back = 33,
    };
    try testing.expect(sameTiming(2560, 1440, 2719, 1480, own));
    // The standard's 2560x1440 at 60 has a longer line.
    var other = own;
    other.h_front = 160;
    try testing.expect(!sameTiming(2560, 1440, 2719, 1480, other));
    try testing.expect(!sameTiming(1920, 1080, 2719, 1480, own));
    var interlaced = own;
    interlaced.flags = rtg.modes.RTGTM_INTERLACED;
    try testing.expect(!sameTiming(2560, 1440, 2719, 1480, interlaced));
}

comptime {
    // The results as the SDK names them.
    const assert = @import("std").debug.assert;
    assert(@intFromEnum(i2c.Result.ok) == tags.RTG_AMD_DDC_OK);
    assert(@intFromEnum(i2c.Result.busy) == tags.RTG_AMD_DDC_BUSY);
    assert(@intFromEnum(i2c.Result.nack) == tags.RTG_AMD_DDC_NO_ANSWER);
    assert(@intFromEnum(i2c.Result.timeout) == tags.RTG_AMD_DDC_TIMEOUT);
    assert(@intFromEnum(i2c.Result.failed) == tags.RTG_AMD_DDC_FAILED);
    assert(@intFromEnum(i2c.Result.too_long) == tags.RTG_AMD_DDC_TOO_LONG);
    assert(no_line == 0xFF);
}
