// SPDX-License-Identifier: MPL-2.0
//! The codec's ways in: a pin meant for sound coming into the machine,
//! the converter that turns what it hears into a stream, and what has
//! to be set between the two.
//!
//! **A way in is what the pin says it is.** A pin that can take sound
//! in and whose configuration default names a microphone, a line in or
//! an aux input is one - a jack on the outside, or a microphone built
//! into the machine. One whose default says nothing is wired to it is
//! not, whatever it could do, and neither is a pin that only drives: so
//! a headset jack's microphone is the microphone pin the machine's maker
//! wired beside the headphones, and is found as any other.
//!
//! **The way is searched for from the converter.** A converter's inputs
//! are followed - through mixers and selectors, never through another
//! pin or converter - until the pin is reached, and every step is
//! written down with the input it takes (`Input.path`). The search is
//! widened one step at a time, so the way found is the shortest: a codec
//! often reaches a pin a second time through the mixer that also carries
//! what the machine plays, and recording through it would record that
//! too. At each length a converter no earlier way in took is tried
//! before one that is taken, so where a codec has two converters two of
//! its ways in can record at once.
//!
//! **Switching a way in on** sets what the search wrote down: the pin
//! told to take sound in, with the bias a microphone's capsule is
//! powered by - four fifths of the supply where the pin has it, half or
//! all of it where not; every node on the way woken; a selector and a
//! converter told which input to take, and a mixer that input opened
//! and every other one closed, so that nothing else is mixed into what
//! is recorded; and every amplifier on the way unmuted at the step that
//! neither raises nor lowers. A converter or a selector has its input
//! amplifiers set alike: some codecs have one for each input and some
//! one for all of them, whichever input is named, and a selector hears
//! only the input it takes.
//!
//! **A microphone is boosted.** A codec puts an amplifier that only
//! raises - its step of no change its lowest - by a microphone's pin:
//! on the pin's own way in, or on the selector behind it. The first such
//! amplifier met from the pin is set to 20 dB for a microphone, as near
//! as its steps come without passing it, which brings a voice a little
//! way from it to a level a recording keeps; a line in is taken at no
//! change. What a program records at is its own volume, on top.
//!
//! **What is plugged in is followed.** A jack that can tell is asked
//! whether anything is in it as its source is made, which orders the
//! sources, again as a recording starts, which says so in the log, and
//! every two seconds by the driver's watch, which moves the source when
//! a plug has gone in or come out (`rankOf`). A recording goes on from
//! the jack it started on.

const std = @import("std");
const sdk = @import("sdk");
const rta = sdk.rta;
const RtaBase = sdk.interface.rta.RtaBase;
const controller = @import("controller.zig");
const Controller = controller.Controller;
const codec_file = @import("codec.zig");
const Codec = codec_file.Codec;
const Step = codec_file.Step;
const verbs = @import("verbs.zig");

/// How many ways in a codec keeps. A machine has a microphone jack, one
/// built in, a line in and one or two more; this is past all of them.
pub const max_inputs = 6;

/// How many of its input converters are looked at.
const max_converters = 8;

/// One way into the machine: the pin, the converter that takes what it
/// hears, and the way between them.
pub const Input = struct {
    /// The input converter, which the stream is taken from.
    converter: u8 = 0,
    /// The pin, which is told to take sound in.
    pin: u8 = 0,
    /// What its configuration default says: what it is for, whether it is
    /// a jack or fixed inside the machine, and where it is.
    device: u4 = 0,
    connectivity: u2 = 0,
    location: u6 = 0,
    /// The bias the pin puts out while it records, `pin_control_vref_*`.
    bias: u8 = verbs.pin_control_vref_hiz,
    /// What the converter takes: `param_pcm`'s rate and size bits.
    pcm: u32 = 0,
    /// The nodes from the converter towards the pin, the converter first,
    /// each with the input the way takes.
    path: [codec_file.search_depth]Step = @splat(.{}),
    path_len: u8 = 0,
};

/// Every way in of the codec's audio function group: each pin wired as
/// one, with the converter and the way that reach it. A pin wired as one
/// that no converter reaches is said in the log and left out.
pub fn findInputs(c: *Controller, codec: *Codec) void {
    const address = codec.address;
    const widgets = codec_file.ask(c, address, codec.group, verbs.parameter(verbs.param_node_count)) orelse return;
    const first: u8 = @truncate(widgets >> 16);
    const count: u8 = @truncate(widgets);
    var converters: [max_converters]u8 = undefined;
    var converter_count: usize = 0;
    var at: u8 = 0;
    while (at < count) : (at += 1) {
        const node = first + at;
        const capability = codec_file.ask(c, address, node, verbs.parameter(verbs.param_widget_cap)) orelse continue;
        if (verbs.widgetKind(capability) != verbs.widget_input) continue;
        // A digital receiver's converter hears a link, not a pin's sound.
        if (capability & verbs.widget_digital != 0) continue;
        // The ring is two channels a frame, and a converter of one would
        // fill it with a stream of another shape.
        if (capability & verbs.widget_stereo == 0) {
            codec_file.trace(c, "converter %d takes one channel: not used", .{@as(u32, node)});
            continue;
        }
        if (converter_count == max_converters) break;
        converters[converter_count] = node;
        converter_count += 1;
    }
    if (converter_count == 0) return;
    at = 0;
    while (at < count) : (at += 1) {
        if (codec.input_count == max_inputs) return;
        const node = first + at;
        const capability = codec_file.ask(c, address, node, verbs.parameter(verbs.param_widget_cap)) orelse continue;
        if (verbs.widgetKind(capability) != verbs.widget_pin) continue;
        const pin_cap = codec_file.ask(c, address, node, verbs.parameter(verbs.param_pin_cap)) orelse continue;
        if (pin_cap & verbs.pin_cap_input == 0) continue;
        const config = codec_file.ask(c, address, node, verbs.pin_config_default) orelse continue;
        const device = verbs.pinDevice(config);
        const connectivity = verbs.pinConnectivity(config);
        if (connectivity == verbs.connectivity_none or !recorded(device)) {
            codec_file.note(c, "pin %d can take sound in, but is not wired as a way in (configuration %x)", .{
                @as(u32, node), config,
            });
            continue;
        }
        var input: Input = .{
            .pin = node,
            .device = device,
            .connectivity = connectivity,
            .location = verbs.pinLocation(config),
            .bias = biasFor(device, pin_cap),
        };
        if (!wayTo(c, codec, &input, converters[0..converter_count])) {
            codec_file.note(c, "pin %d: no converter takes what it hears", .{@as(u32, node)});
            continue;
        }
        input.pcm = codec_file.convertersPcm(c, codec, input.converter);
        codec.inputs[codec.input_count] = input;
        codec.input_count += 1;
    }
}

/// Whether a pin wired for this is recorded from: a microphone, a line
/// in, an aux input. A CD player's lines and a digital receiver are not.
fn recorded(device: u4) bool {
    return device == verbs.device_mic or device == verbs.device_line_in or device == verbs.device_aux;
}

/// The bias a pin of `pin_cap` puts out for what it is wired as: for a
/// microphone four fifths of the supply, else half or all of it, by what
/// the pin has; for anything else none.
fn biasFor(device: u4, pin_cap: u32) u8 {
    if (device != verbs.device_mic) return verbs.pin_control_vref_hiz;
    if (pin_cap & verbs.pin_cap_vref_80 != 0) return verbs.pin_control_vref_80;
    if (pin_cap & verbs.pin_cap_vref_50 != 0) return verbs.pin_control_vref_50;
    if (pin_cap & verbs.pin_cap_vref_100 != 0) return verbs.pin_control_vref_100;
    return verbs.pin_control_vref_hiz;
}

/// The shortest way from one of `converters` to the input's pin, written
/// into it with its converter: at each length a converter no earlier way
/// in took first. False where none reaches the pin.
fn wayTo(c: *Controller, codec: *Codec, input: *Input, converters: []const u8) bool {
    var limit: u32 = 1;
    while (limit <= codec_file.search_depth) : (limit += 1) {
        for ([_]bool{ true, false }) |untaken_only| {
            for (converters) |converter| {
                if (untaken_only and taken(codec, converter)) continue;
                var length: u8 = 0;
                if (reaches(c, codec, converter, input.pin, limit, &input.path, &length)) {
                    input.converter = converter;
                    input.path_len = length;
                    return true;
                }
            }
        }
    }
    return false;
}

/// Whether an earlier way in of the codec records through `converter`.
fn taken(codec: *const Codec, converter: u8) bool {
    for (codec.inputs[0..codec.input_count]) |*each| {
        if (each.converter == converter) return true;
    }
    return false;
}

/// Whether `pin` is reached from `node` in at most `depth` steps, with
/// every node gone through written into `path` with the input it was
/// left by. A search starts on a converter; past it only a mixer or a
/// selector is gone through.
fn reaches(c: *Controller, codec: *Codec, node: u8, pin: u8, depth: u32, path: *[codec_file.search_depth]Step, length: *u8) bool {
    if (node == pin) return true;
    if (depth == 0) return false;
    const here = length.*;
    if (here == codec_file.search_depth) return false;
    const address = codec.address;
    const capability = codec_file.ask(c, address, node, verbs.parameter(verbs.param_widget_cap)) orelse return false;
    const kind = verbs.widgetKind(capability);
    const passes = kind == verbs.widget_mixer or kind == verbs.widget_selector or
        (here == 0 and kind == verbs.widget_input);
    if (!passes) return false;
    if (capability & verbs.widget_conn_list == 0) return false;
    const count = codec_file.ask(c, address, node, verbs.parameter(verbs.param_connections)) orelse return false;
    const entries = count & verbs.connections_count;
    const long = count & verbs.connections_long != 0;
    var index: u8 = 0;
    while (index < entries) : (index += 1) {
        const from = codec_file.connection(c, codec, node, index, long) orelse continue;
        if (from == 0) continue;
        path[here] = .{ .node = node, .from = index };
        length.* = here + 1;
        if (reaches(c, codec, from, pin, depth - 1, path, length)) return true;
    }
    length.* = here;
    return false;
}

/// Whether the input is a microphone built into the machine rather than
/// a jack: fixed, or placed inside.
fn inside(input: *const Input) bool {
    return input.connectivity == verbs.connectivity_fixed or
        verbs.locationGross(input.location) == verbs.location_internal;
}

/// What a way in is called, from what its pin is for and where it is.
pub fn nameOf(input: *const Input) [*:0]const u8 {
    const side = verbs.locationSide(input.location);
    return switch (input.device) {
        verbs.device_mic => if (inside(input))
            "Internal mic"
        else if (side == verbs.location_front)
            "Front mic"
        else if (side == verbs.location_rear)
            "Rear mic"
        else
            "Mic",
        verbs.device_line_in => if (side == verbs.location_front and !inside(input)) "Front line in" else "Line in",
        else => "Aux in",
    };
}

/// Which way in a machine records from before any other, highest first:
/// a microphone plugged into a jack - it was plugged in to be used -
/// then one built into the machine, a line in, an aux input. A jack with
/// nothing in it (`empty`, from `codec.pinEmpty`) comes after all of
/// them, below zero - the priority a way in is made at when none is
/// named - and above the null source, its kind still ordering it among
/// the other empty jacks.
pub fn rankOf(input: *const Input, empty: bool) i8 {
    const rank: i8 = switch (input.device) {
        verbs.device_mic => if (inside(input)) 25 else 30,
        verbs.device_line_in => 20,
        else => 15,
    };
    return if (empty) rank - empty_below else rank;
}

/// A way in's source moved for what its jack now sees: to the rank that
/// gives it on rta's list, and said to be plugged in or not. The rank
/// back.
pub fn moveSource(rb: *RtaBase, source: *rta.AudioSource, input: *const Input, empty: bool) i8 {
    const rank = rankOf(input, empty);
    _ = rb.SetSourcePri(source, rank);
    _ = rb.SetSourcePlugged(source, !empty);
    return rank;
}

/// How far an empty jack drops: below zero from the highest rank there
/// is.
const empty_below = 40;

/// The rates a way in is offered at, in the order its modes are listed:
/// 48000 first, the rate the machine runs at when nothing asks for
/// another, then the rest by how often they are asked for.
pub const rates = [_]u32{ 48_000, 44_100, 96_000, 88_200, 32_000, 22_050, 16_000, 11_025, 8_000, 192_000, 176_400 };

/// Which of `rates` a converter of `pcm` takes, in that order, written
/// into `into`; how many. None where it takes no 16-bit samples, which
/// are what a source's ring holds.
pub fn ratesOf(pcm: u32, into: *[rates.len]u32) u32 {
    if (pcm & verbs.pcm_bits_16 == 0) return 0;
    var count: u32 = 0;
    for (rates) |rate| {
        if (pcm & verbs.rateBit(rate) == 0) continue;
        into[count] = rate;
        count += 1;
    }
    return count;
}

/// The way in switched on: the group, the converter, every node on the
/// way and the pin awake; the pin taking sound in with its bias; each
/// node told which input to take; and the amplifiers opened, the first
/// one met from the pin that only raises boosting a microphone.
pub fn routeOn(c: *Controller, codec: *Codec, input: *const Input) void {
    const address = codec.address;
    _ = codec_file.ask(c, address, codec.group, verbs.powerSet(verbs.power_d0));
    _ = codec_file.ask(c, address, input.converter, verbs.powerSet(verbs.power_d0));
    // Only a microphone is boosted: anything else starts as if it had
    // been.
    var boosted = input.device != verbs.device_mic;
    _ = codec_file.ask(c, address, input.pin, verbs.powerSet(verbs.power_d0));
    _ = codec_file.ask(c, address, input.pin, verbs.pinControlSet(verbs.pin_control_in | input.bias));
    const pin_amp = codec_file.inAmpCap(c, codec, input.pin);
    if (pin_amp != 0) openAmp(c, codec, input.pin, false, 0, pin_amp, &boosted);
    // From the pin back to the converter, so that the boost met first is
    // the one nearest the pin.
    var at = input.path_len;
    while (at > 0) {
        at -= 1;
        const step = input.path[at];
        _ = codec_file.ask(c, address, step.node, verbs.powerSet(verbs.power_d0));
        const capability = codec_file.ask(c, address, step.node, verbs.parameter(verbs.param_widget_cap)) orelse continue;
        const kind = verbs.widgetKind(capability);
        if (kind != verbs.widget_input) {
            const out_amp = codec_file.outAmpCap(c, codec, step.node);
            if (out_amp != 0) openAmp(c, codec, step.node, true, 0, out_amp, &boosted);
        }
        const count = codec_file.ask(c, address, step.node, verbs.parameter(verbs.param_connections)) orelse 0;
        const entries: u8 = @intCast(@max(count & verbs.connections_count, 1));
        const in_amp = codec_file.inAmpCap(c, codec, step.node);
        if (kind == verbs.widget_mixer) {
            // A mixer sums what comes in: the way's input opened and every
            // other one closed, so that only this pin is heard.
            if (in_amp == 0) continue;
            var index: u8 = 0;
            while (index < entries) : (index += 1) {
                if (index == step.from) {
                    openAmp(c, codec, step.node, false, index, in_amp, &boosted);
                } else {
                    closeAmp(c, codec, step.node, index, in_amp);
                }
            }
            continue;
        }
        if (entries > 1) _ = codec_file.ask(c, address, step.node, verbs.connectionSelectSet(step.from));
        if (in_amp == 0) continue;
        // Every input amplifier alike: what the step's own amplifier is
        // set to - a boost or no change - is what each one is set to.
        const step_boosted = boosted;
        var index: u8 = 0;
        while (index < entries) : (index += 1) {
            boosted = step_boosted;
            openAmp(c, codec, step.node, false, index, in_amp, &boosted);
        }
    }
}

/// The way in switched off: the pin no longer taking sound in and its
/// bias off, the converter let go of its stream and asleep.
pub fn routeOff(c: *Controller, codec: *Codec, input: *const Input) void {
    const address = codec.address;
    _ = codec_file.ask(c, address, input.pin, verbs.pinControlSet(0));
    _ = codec_file.ask(c, address, input.converter, verbs.streamChannelSet(0, 0));
    _ = codec_file.ask(c, address, input.converter, verbs.powerSet(verbs.power_d3));
}

/// The converter told which stream to send its samples on and in what
/// shape - the shape the stream descriptor was given.
pub fn take(c: *Controller, codec: *Codec, input: *const Input, tag: u4, shape: u16) void {
    _ = codec_file.ask(c, codec.address, input.converter, verbs.formatSet(shape));
    _ = codec_file.ask(c, codec.address, input.converter, verbs.streamChannelSet(tag, 0));
}

/// An amplifier opened: unmuted, at the step of no change - or, where
/// nothing on the way has been boosted yet and this one only raises, at
/// the boost (`boostStep`).
fn openAmp(c: *Controller, codec: *Codec, node: u8, output: bool, index: u8, amp: u32, boosted: *bool) void {
    var step: u8 = verbs.ampOffset(amp);
    if (!boosted.* and step == 0 and verbs.ampSteps(amp) != 0) {
        step = boostStep(amp);
        boosted.* = true;
    }
    _ = codec_file.ask(c, codec.address, node, verbs.ampSet(output, !output, true, true, index, false, @truncate(step)));
}

/// One input amplifier of a mixer closed: muted where it can be, at its
/// lowest step where it cannot.
fn closeAmp(c: *Controller, codec: *Codec, node: u8, index: u8, amp: u32) void {
    const mute = amp & verbs.amp_can_mute != 0;
    _ = codec_file.ask(c, codec.address, node, verbs.ampSet(false, true, true, true, index, mute, 0));
}

/// A microphone's boost, in quarters of a decibel.
const boost_quarters: u32 = 20 * 4;

/// The step of an amplifier that only raises which comes nearest the
/// boost without passing it: a step is `ampStepSize + 1` quarters of a
/// decibel.
pub fn boostStep(amp: u32) u8 {
    const quarters: u32 = @as(u32, verbs.ampStepSize(amp)) + 1;
    const steps: u32 = boost_quarters / quarters;
    return @intCast(@min(steps, verbs.ampSteps(amp)));
}

test "a microphone's boost: 20 dB in steps of 10 or 12, and no more than the amplifier has" {
    // Steps of ten decibels - 40 quarters - three of them above none.
    try std.testing.expectEqual(@as(u8, 2), boostStep(0x0027_0300));
    // Steps of twelve: one, since two would pass it.
    try std.testing.expectEqual(@as(u8, 1), boostStep(0x002f_0400));
    // Steps of a decibel and a half, only eight of them.
    try std.testing.expectEqual(@as(u8, 8), boostStep(0x0005_0800));
}

test "the rates a way in is offered at: 48000 first, and none without 16-bit samples" {
    var into: [rates.len]u32 = undefined;
    // 44100, 48000, 96000 and 192000 in 16, 20 and 24 bits.
    const count = ratesOf(0x000e_0560, &into);
    try std.testing.expectEqualSlices(u32, &.{ 48_000, 44_100, 96_000, 192_000 }, into[0..count]);
    try std.testing.expectEqual(@as(u32, 0), ratesOf(0x0008_0560, &into));
}

test "a plugged microphone first, a built-in one next, an empty jack below zero" {
    const jack = Input{ .device = verbs.device_mic, .connectivity = verbs.connectivity_jack, .location = 0x02 };
    const built_in = Input{ .device = verbs.device_mic, .connectivity = verbs.connectivity_fixed, .location = 0x10 };
    const line = Input{ .device = verbs.device_line_in, .connectivity = verbs.connectivity_jack, .location = 0x01 };
    try std.testing.expect(rankOf(&jack, false) > rankOf(&built_in, false));
    try std.testing.expect(rankOf(&built_in, false) > rankOf(&line, false));
    try std.testing.expect(rankOf(&jack, true) < 0);
    try std.testing.expect(rankOf(&line, true) < rankOf(&jack, true));
    // Above the null source rta keeps at the end of the list.
    try std.testing.expect(rankOf(&Input{ .device = verbs.device_aux }, true) > -100);
    try std.testing.expectEqualStrings("Front mic", std.mem.span(nameOf(&jack)));
    try std.testing.expectEqualStrings("Internal mic", std.mem.span(nameOf(&built_in)));
    try std.testing.expectEqualStrings("Line in", std.mem.span(nameOf(&line)));
}
