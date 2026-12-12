// SPDX-License-Identifier: MPL-2.0
//! The codec walk on codecs recorded from machines: what is found of
//! each, what is sent to switch a way in on, and how a plug put into a
//! jack and pulled out again moves its source on rta's list.
//!
//! **A recorded codec answers as the chip did.** Each file in `codecs/`
//! is a listing of one codec's audio function group - every node with
//! its capabilities, its amplifiers, its pin's configuration and its
//! connections - and `Recorded` reads it back. The controller's `bench`
//! answers every verb from it, the way the chip on the link would, and
//! writes down every verb that sets something, so a test reads what the
//! driver found and then what it told the codec, in the order it did.

const std = @import("std");
const testing = std.testing;
const kexec = @import("../../exec/exec.zig");
const controller = @import("controller.zig");
const Controller = controller.Controller;
const codec_file = @import("codec.zig");
const Codec = codec_file.Codec;
const input_file = @import("input.zig");
const verbs = @import("verbs.zig");
const sdk = @import("sdk");
const rta = sdk.rta;
const rta_library = @import("../../rta/rta.zig");

const alc269vc = @embedFile("codecs/alc269vc.txt");
const cx20590 = @embedFile("codecs/cx20590.txt");

/// One node as the listing has it.
const Node = struct {
    present: bool = false,
    widget_cap: u32 = 0,
    in_amp: u32 = 0,
    out_amp: u32 = 0,
    pin_cap: u32 = 0,
    config: u32 = 0,
    pcm: u32 = 0,
    connections: [16]u8 = @splat(0),
    connection_count: u8 = 0,
};

/// A codec's listing read back: its root's answers, its group's, and
/// every node's.
const Recorded = struct {
    vendor: u32 = 0,
    revision: u32 = 0,
    group_pcm: u32 = 0,
    group_in_amp: u32 = 0,
    group_out_amp: u32 = 0,
    nodes: [256]Node = @splat(.{}),
    first: u8 = 0xff,
    last: u8 = 0,

    fn read(text: []const u8) Recorded {
        var recorded: Recorded = .{};
        // Which PCM the rate and size lines are for, and whether the next
        // line is a connection list.
        var pcm_of: ?*u32 = null;
        var node: ?*Node = null;
        var connections_next = false;
        var lines = std.mem.splitScalar(u8, text, '\n');
        while (lines.next()) |raw| {
            const line = std.mem.trim(u8, raw, " \r");
            if (connections_next) {
                connections_next = false;
                const into = node.?;
                var words = std.mem.tokenizeScalar(u8, line, ' ');
                while (words.next()) |word| {
                    into.connections[into.connection_count] = @intCast(hexOf(word));
                    into.connection_count += 1;
                }
                continue;
            }
            if (std.mem.startsWith(u8, line, "Vendor Id:")) {
                recorded.vendor = hexOf(line);
            } else if (std.mem.startsWith(u8, line, "Revision Id:")) {
                recorded.revision = hexOf(line);
            } else if (std.mem.startsWith(u8, line, "Default PCM:")) {
                pcm_of = &recorded.group_pcm;
            } else if (std.mem.startsWith(u8, line, "Default Amp-In caps:")) {
                recorded.group_in_amp = ampOf(line);
            } else if (std.mem.startsWith(u8, line, "Default Amp-Out caps:")) {
                recorded.group_out_amp = ampOf(line);
            } else if (std.mem.startsWith(u8, line, "Node 0x")) {
                const number: u8 = @intCast(hexOf(line));
                const found = &recorded.nodes[number];
                found.present = true;
                found.widget_cap = hexOf(line[std.mem.indexOf(u8, line, "wcaps").?..]);
                recorded.first = @min(recorded.first, number);
                recorded.last = @max(recorded.last, number);
                node = found;
                pcm_of = null;
            } else if (node) |at| {
                if (std.mem.startsWith(u8, line, "Amp-In caps:")) {
                    at.in_amp = ampOf(line);
                } else if (std.mem.startsWith(u8, line, "Amp-Out caps:")) {
                    at.out_amp = ampOf(line);
                } else if (std.mem.startsWith(u8, line, "Pincap ")) {
                    at.pin_cap = hexOf(line);
                } else if (std.mem.startsWith(u8, line, "Pin Default ")) {
                    at.config = hexOf(line);
                } else if (std.mem.startsWith(u8, line, "PCM:")) {
                    pcm_of = &at.pcm;
                } else if (std.mem.startsWith(u8, line, "Connection:")) {
                    connections_next = true;
                }
            }
            if (pcm_of) |pcm| {
                if (std.mem.startsWith(u8, line, "rates [")) pcm.* |= hexOf(line);
                if (std.mem.startsWith(u8, line, "bits [")) pcm.* |= hexOf(line) << 16;
            }
        }
        return recorded;
    }

    /// The first number written as `0x...` in `text`.
    fn hexOf(text: []const u8) u32 {
        const at = std.mem.indexOf(u8, text, "0x").? + 2;
        var end = at;
        while (end < text.len and std.ascii.isHex(text[end])) end += 1;
        return std.fmt.parseInt(u32, text[at..end], 16) catch unreachable;
    }

    /// An amplifier's line as the capability its parameter answers.
    fn ampOf(line: []const u8) u32 {
        if (std.mem.indexOf(u8, line, "N/A") != null) return 0;
        const offset = hexOf(line[std.mem.indexOf(u8, line, "ofs=").?..]);
        const steps = hexOf(line[std.mem.indexOf(u8, line, "nsteps=").?..]);
        const size = hexOf(line[std.mem.indexOf(u8, line, "stepsize=").?..]);
        const mute: u32 = if (std.mem.indexOf(u8, line, "mute=1") != null) 1 else 0;
        return offset | steps << 8 | size << 16 | mute << 31;
    }
};

/// A verb that set something, as it was sent.
const Sent = struct { node: u8, payload: u20 };

/// The recorded codec on the link: it answers what is asked and keeps
/// what is set.
const Fake = struct {
    bench: controller.Bench = .{ .answer = &answer },
    codec: *const Recorded,
    /// Whether a jack says something is plugged into it.
    plugged: bool = true,
    sent: [1024]Sent = undefined,
    sent_count: usize = 0,

    fn answer(bench: *controller.Bench, address: u4, number: u8, payload: u20) ?u32 {
        const fake: *Fake = @fieldParentPtr("bench", bench);
        if (address != 0) return null;
        const recorded = fake.codec;
        const kind: u4 = @truncate(payload >> 16);
        if (kind == 0x7 or kind == 0x3 or kind == 0x2) {
            fake.sent[fake.sent_count] = .{ .node = number, .payload = payload };
            fake.sent_count += 1;
            return 0;
        }
        if (kind != 0xf) return 0;
        const verb: u12 = @truncate(payload >> 8);
        const data: u8 = @truncate(payload);
        if (verb == 0xf00) {
            return switch (number) {
                0 => switch (data) {
                    verbs.param_vendor_id => recorded.vendor,
                    verbs.param_revision => recorded.revision,
                    verbs.param_node_count => 0x0001_0001,
                    else => 0,
                },
                1 => switch (data) {
                    verbs.param_function_type => verbs.function_audio,
                    verbs.param_node_count => @as(u32, recorded.first) << 16 | (recorded.last - recorded.first + 1),
                    verbs.param_pcm => recorded.group_pcm,
                    verbs.param_in_amp_cap => recorded.group_in_amp,
                    verbs.param_out_amp_cap => recorded.group_out_amp,
                    else => 0,
                },
                else => {
                    const node = &recorded.nodes[number];
                    if (!node.present) return null;
                    return switch (data) {
                        verbs.param_widget_cap => node.widget_cap,
                        verbs.param_pcm => node.pcm,
                        verbs.param_pin_cap => node.pin_cap,
                        verbs.param_in_amp_cap => node.in_amp,
                        verbs.param_out_amp_cap => node.out_amp,
                        verbs.param_connections => node.connection_count,
                        else => 0,
                    };
                },
            };
        }
        const node = &recorded.nodes[number];
        return switch (verb) {
            0xf02 => entries: {
                var entries: u32 = 0;
                var index: u8 = 0;
                while (index < 4 and data + index < node.connection_count) : (index += 1) {
                    entries |= @as(u32, node.connections[data + index]) << @intCast(index * 8);
                }
                break :entries entries;
            },
            0xf1c => node.config,
            0xf09 => if (fake.plugged) verbs.pin_sense_present else 0,
            else => 0,
        };
    }

    /// Where `payload` was sent to `node` among what was set, the first
    /// time; null where it never was.
    fn at(fake: *const Fake, node: u8, payload: u20) ?usize {
        for (fake.sent[0..fake.sent_count], 0..) |each, index| {
            if (each.node == node and each.payload == payload) return index;
        }
        return null;
    }

    fn has(fake: *const Fake, node: u8, payload: u20) bool {
        return fake.at(node, payload) != null;
    }

    /// Whether anything at all was set on `node`.
    fn touched(fake: *const Fake, node: u8) bool {
        for (fake.sent[0..fake.sent_count]) |each| {
            if (each.node == node) return true;
        }
        return false;
    }

    fn forget(fake: *Fake) void {
        fake.sent_count = 0;
    }
};

/// An input amplifier opened at `step`, both sides.
fn openIn(index: u8, step: u7) u20 {
    return verbs.ampSet(false, true, true, true, index, false, step);
}

/// An output amplifier opened at `step`, both sides.
fn openOut(step: u7) u20 {
    return verbs.ampSet(true, false, true, true, 0, false, step);
}

/// An input amplifier closed.
fn closedIn(index: u8) u20 {
    return verbs.ampSet(false, true, true, true, index, true, 0);
}

fn findInput(codec: *Codec, pin: u8) ?*input_file.Input {
    for (codec.inputs[0..codec.input_count]) |*input| {
        if (input.pin == pin) return input;
    }
    return null;
}

test "a codec with a microphone jack and one built in: each found, each with a converter of its own" {
    try kexec.setUp();
    defer kexec.deinit();
    const recorded = Recorded.read(alc269vc);
    try testing.expectEqual(@as(u32, 0x10ec0269), recorded.vendor);
    var fake = Fake{ .codec = &recorded };
    var hw = Controller{ .sys = kexec.SysBase.iface(), .bench = &fake.bench };
    var codec: Codec = undefined;
    try testing.expect(codec_file.read(&hw, &codec, 0));

    // The speakers and the headphones are its ways out; the microphone
    // jack, which could drive something too, is not one.
    try testing.expectEqual(@as(u32, 2), codec.output_count);
    for (codec.outputs[0..codec.output_count]) |*output| try testing.expect(output.pin != 0x18);

    // Its two ways in, and none of the pins wired to nothing.
    try testing.expectEqual(@as(u32, 2), codec.input_count);
    const built_in = findInput(&codec, 0x12).?;
    try testing.expectEqual(@as(u8, 0x09), built_in.converter);
    try testing.expectEqual(@as(u8, 2), built_in.path_len);
    try testing.expectEqual(codec_file.Step{ .node = 0x09, .from = 0 }, built_in.path[0]);
    try testing.expectEqual(codec_file.Step{ .node = 0x22, .from = 6 }, built_in.path[1]);
    try testing.expectEqualStrings("Internal mic", std.mem.span(input_file.nameOf(built_in)));
    const jack = findInput(&codec, 0x18).?;
    try testing.expectEqual(@as(u8, 0x08), jack.converter);
    try testing.expectEqual(@as(u8, 2), jack.path_len);
    try testing.expectEqual(codec_file.Step{ .node = 0x08, .from = 0 }, jack.path[0]);
    try testing.expectEqual(codec_file.Step{ .node = 0x23, .from = 0 }, jack.path[1]);
    try testing.expectEqualStrings("Mic", std.mem.span(input_file.nameOf(jack)));
    try testing.expect(input_file.rankOf(jack, false) > input_file.rankOf(built_in, false));
    // 16-bit samples at 44100, 48000, 96000 and 192000 Hz.
    var offered: [input_file.rates.len]u32 = undefined;
    const count = input_file.ratesOf(jack.pcm, &offered);
    try testing.expectEqualSlices(u32, &.{ 48_000, 44_100, 96_000, 192_000 }, offered[0..count]);

    // The jack switched on: taking sound in with four fifths of the
    // supply as its bias, boosted by 20 dB on its own amplifier, which
    // has steps of ten; the mixer letting the jack through and nothing
    // else; the converter's own amplifier at no change, and taking
    // stream 9 in the shape asked for.
    fake.forget();
    input_file.routeOn(&hw, &codec, jack);
    input_file.take(&hw, &codec, jack, 9, 0x0011);
    try testing.expect(fake.has(0x18, verbs.pinControlSet(verbs.pin_control_in | verbs.pin_control_vref_80)));
    try testing.expect(fake.has(0x18, openIn(0, 2)));
    try testing.expect(fake.has(0x23, openIn(0, 0)));
    for (1..6) |index| try testing.expect(fake.has(0x23, closedIn(@intCast(index))));
    try testing.expect(fake.has(0x08, openIn(0, 0x17)));
    // One input: nothing to select.
    try testing.expect(!fake.has(0x08, verbs.connectionSelectSet(0)));
    try testing.expect(fake.has(0x08, verbs.formatSet(0x0011)));
    try testing.expect(fake.has(0x08, verbs.streamChannelSet(9, 0)));
    // The shape before the stream, so the converter never sends in the
    // one it had.
    try testing.expect(fake.at(0x08, verbs.formatSet(0x0011)).? < fake.at(0x08, verbs.streamChannelSet(9, 0)).?);
    // Nothing of the other way in, nor the mixer behind the speakers.
    try testing.expect(!fake.touched(0x09));
    try testing.expect(!fake.touched(0x22));
    try testing.expect(!fake.touched(0x0b));

    // The built-in microphone through the other mixer: its input 6
    // opened and the rest closed, its pin boosted the same.
    fake.forget();
    input_file.routeOn(&hw, &codec, built_in);
    try testing.expect(fake.has(0x12, verbs.pinControlSet(verbs.pin_control_in)));
    try testing.expect(fake.has(0x12, openIn(0, 2)));
    try testing.expect(fake.has(0x22, openIn(6, 0)));
    for (0..6) |index| try testing.expect(fake.has(0x22, closedIn(@intCast(index))));
    try testing.expect(fake.has(0x09, openIn(0, 0x17)));

    // Switched off: the pin no longer taking sound in, the converter let
    // go of its stream and put to sleep.
    fake.forget();
    input_file.routeOff(&hw, &codec, jack);
    try testing.expect(fake.has(0x18, verbs.pinControlSet(0)));
    try testing.expect(fake.has(0x08, verbs.streamChannelSet(0, 0)));
    try testing.expect(fake.has(0x08, verbs.powerSet(verbs.power_d3)));
    try kexec.expectNoLeaks();
}

test "a codec whose converters take their input through selectors, the boost behind the jack" {
    try kexec.setUp();
    defer kexec.deinit();
    const recorded = Recorded.read(cx20590);
    try testing.expectEqual(@as(u32, 0x14f1506e), recorded.vendor);
    var fake = Fake{ .codec = &recorded };
    var hw = Controller{ .sys = kexec.SysBase.iface(), .bench = &fake.bench };
    var codec: Codec = undefined;
    try testing.expect(codec_file.read(&hw, &codec, 0));

    try testing.expectEqual(@as(u32, 2), codec.output_count);
    for (codec.outputs[0..codec.output_count]) |*output| try testing.expect(output.pin != 0x1b);
    try testing.expectEqual(@as(u32, 2), codec.input_count);
    const jack = findInput(&codec, 0x1b).?;
    try testing.expectEqual(@as(u8, 0x14), jack.converter);
    try testing.expectEqual(@as(u8, 2), jack.path_len);
    try testing.expectEqual(codec_file.Step{ .node = 0x14, .from = 0 }, jack.path[0]);
    try testing.expectEqual(codec_file.Step{ .node = 0x17, .from = 1 }, jack.path[1]);
    // The built-in microphone straight into the next converter, which no
    // way in has taken yet.
    const built_in = findInput(&codec, 0x23).?;
    try testing.expectEqual(@as(u8, 0x15), built_in.converter);
    try testing.expectEqual(@as(u8, 1), built_in.path_len);
    try testing.expectEqual(codec_file.Step{ .node = 0x15, .from = 2 }, built_in.path[0]);

    // The jack: its pin has no amplifier, so the selector's output one
    // boosts it, in steps of ten; the selector and the converter told
    // which input to take; the converter's amplifiers, which it may have
    // one of per input, every one at no change.
    fake.forget();
    input_file.routeOn(&hw, &codec, jack);
    try testing.expect(fake.has(0x1b, verbs.pinControlSet(verbs.pin_control_in | verbs.pin_control_vref_80)));
    try testing.expect(fake.has(0x17, openOut(2)));
    try testing.expect(fake.has(0x17, verbs.connectionSelectSet(1)));
    try testing.expect(fake.has(0x14, verbs.connectionSelectSet(0)));
    for (0..4) |index| try testing.expect(fake.has(0x14, openIn(@intCast(index), 0x4a)));
    // No amplifier is set where there is none: the pin has no input one.
    for (fake.sent[0..fake.sent_count]) |each| {
        if (each.node == 0x1b) try testing.expect(each.payload >> 16 != 0x3);
    }

    // The built-in microphone: its own amplifier boosts it, by one step
    // of twelve, the most that does not pass 20 dB; nothing after it is.
    fake.forget();
    input_file.routeOn(&hw, &codec, built_in);
    try testing.expect(fake.has(0x23, verbs.pinControlSet(verbs.pin_control_in)));
    try testing.expect(fake.has(0x23, openIn(0, 1)));
    try testing.expect(fake.has(0x15, verbs.connectionSelectSet(2)));
    try testing.expect(fake.has(0x15, openIn(2, 0x4a)));
    try testing.expect(!fake.touched(0x17));
    try kexec.expectNoLeaks();
}

test "an empty microphone jack is ranked below zero, and the one built in above it" {
    try kexec.setUp();
    defer kexec.deinit();
    const recorded = Recorded.read(alc269vc);
    var fake = Fake{ .codec = &recorded, .plugged = false };
    var hw = Controller{ .sys = kexec.SysBase.iface(), .bench = &fake.bench };
    var codec: Codec = undefined;
    try testing.expect(codec_file.read(&hw, &codec, 0));
    const jack = findInput(&codec, 0x18).?;
    const built_in = findInput(&codec, 0x12).?;
    const empty = codec_file.pinEmpty(&hw, &codec, jack.pin, jack.connectivity);
    try testing.expect(empty);
    // A pin fixed inside the machine is never asked, and is in use.
    try testing.expect(!codec_file.pinEmpty(&hw, &codec, built_in.pin, built_in.connectivity));
    try testing.expect(input_file.rankOf(jack, empty) < 0);
    try testing.expect(input_file.rankOf(built_in, false) > input_file.rankOf(jack, empty));
    try kexec.expectNoLeaks();
}

/// A source of rta's test driver at `rank`, standing in for one of this
/// driver's: what is moved on the list is the same.
fn sourceAt(lib: *sdk.interface.rta.RtaBase, rank: i8) *rta.AudioSource {
    const tags = [_]sdk.utility.TagItem{ .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, rank)) }, .{} };
    return lib.CreateSourceTagList("capture", &tags).?;
}

test "a microphone plugged in after the start rises above the one built in, and drops 40 pulled out" {
    const rb = try rta_library.setUpForTests();
    defer kexec.deinit();
    const lib = rb.iface();
    const recorded = Recorded.read(alc269vc);
    var fake = Fake{ .codec = &recorded, .plugged = false };
    var hw = Controller{ .sys = kexec.SysBase.iface(), .bench = &fake.bench };
    var codec: Codec = undefined;
    try testing.expect(codec_file.read(&hw, &codec, 0));
    const jack = findInput(&codec, 0x18).?;
    const built_in = findInput(&codec, 0x12).?;
    // The jack is looked at; the microphone built in has nothing to say.
    try testing.expect(codec_file.canSense(&hw, &codec, jack.pin, jack.connectivity));
    try testing.expect(!codec_file.canSense(&hw, &codec, built_in.pin, built_in.connectivity));

    // Made as the driver makes them at the start, with the jack empty.
    const built_in_source = sourceAt(lib, input_file.rankOf(built_in, false));
    const empty = codec_file.pinEmpty(&hw, &codec, jack.pin, jack.connectivity);
    try testing.expect(empty);
    const jack_source = sourceAt(lib, input_file.rankOf(jack, empty));
    _ = lib.SetSourcePlugged(jack_source, false);
    try testing.expectEqual(built_in_source, lib.NextSource(null).?);

    // A plug goes in: the jack says so, and its source is the first.
    fake.plugged = true;
    try testing.expectEqual(@as(?bool, true), codec_file.jackSense(&hw, &codec, jack.pin));
    try testing.expectEqual(@as(i8, 30), input_file.moveSource(lib, jack_source, jack, false));
    try testing.expectEqual(jack_source, lib.NextSource(null).?);
    try testing.expectEqual(built_in_source, lib.NextSource(jack_source).?);
    try testing.expect(jack_source.flags & rta.sources.AUDIOSRCF_UNPLUGGED == 0);

    // Pulled out: 40 down, below the microphone built in again.
    fake.plugged = false;
    try testing.expectEqual(@as(?bool, false), codec_file.jackSense(&hw, &codec, jack.pin));
    try testing.expectEqual(@as(i8, -10), input_file.moveSource(lib, jack_source, jack, true));
    try testing.expectEqual(built_in_source, lib.NextSource(null).?);
    try testing.expectEqual(jack_source, lib.NextSource(built_in_source).?);
    try testing.expect(jack_source.flags & rta.sources.AUDIOSRCF_UNPLUGGED != 0);

    lib.DeleteSource(jack_source);
    lib.DeleteSource(built_in_source);
    try rta_library.tearDownForTests(rb);
}

test "a jack behind selectors is looked at the same" {
    try kexec.setUp();
    defer kexec.deinit();
    const recorded = Recorded.read(cx20590);
    var fake = Fake{ .codec = &recorded };
    var hw = Controller{ .sys = kexec.SysBase.iface(), .bench = &fake.bench };
    var codec: Codec = undefined;
    try testing.expect(codec_file.read(&hw, &codec, 0));
    const jack = findInput(&codec, 0x1b).?;
    const built_in = findInput(&codec, 0x23).?;
    try testing.expect(codec_file.canSense(&hw, &codec, jack.pin, jack.connectivity));
    try testing.expect(!codec_file.canSense(&hw, &codec, built_in.pin, built_in.connectivity));
    try testing.expectEqual(@as(?bool, true), codec_file.jackSense(&hw, &codec, jack.pin));
    fake.plugged = false;
    try testing.expectEqual(@as(?bool, false), codec_file.jackSense(&hw, &codec, jack.pin));
    try kexec.expectNoLeaks();
}
