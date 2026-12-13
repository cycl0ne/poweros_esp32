// SPDX-License-Identifier: MIT
//! Host tests of uac.device's ways in: a microphone's source made on
//! rta.library from its device's descriptors - its name, its place on
//! the list, its modes and its ring - and given back. They bring up exec,
//! utility.library and rta.library from the ROM, so they are here, where
//! only the test build looks. The bus is not: the frames its transfers
//! bring are `stream.zig`'s tests.

const std = @import("std");
const sdk = @import("sdk");
const usb = sdk.usb;
const d = usb.descriptors;
const usbhc = sdk.devices.usbhc;
const rta = sdk.rta;
const TagItem = sdk.utility.TagItem;
const RtaBase = sdk.interface.rta.RtaBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const host_rom = @import("host_rom");
const kexec = host_rom.exec;
const rta_library = host_rom.rta;
const uac = @import("../uac.zig");
const microphone = @import("../microphone.zig");
const dumps = @import("dumps.zig");

const testing = std.testing;

/// The driver as uac.device registers it, for its sources.
const driver_ops = rta.RtaDriverOps{ .create_source = &microphone.createSource };

/// A cleared microphone, as the bind allocates it.
fn newMicrophone() !*microphone.Microphone {
    const made = try testing.allocator.create(microphone.Microphone);
    @memset(std.mem.asBytes(made), 0);
    return made;
}

test "a headset's microphone: a source by its product's name, ahead of the board's own, a mode for each rate, 48 kHz the default" {
    const rb = try rta_library.setUpForTests();
    defer kexec.deinit();
    const library: *RtaBase = @ptrCast(rb);
    const sys = kexec.SysBase.iface();
    var base: uac.Base = .{ .dev = .{}, .sys_base = sys };
    base.rta_base = library;
    base.utility_base = @ptrCast(sys.OpenLibrary(sdk.interface.utility.NAME, 1).?);
    base.driver = .{
        .node = .{ .name = uac.DRIVER_NAME },
        .type = rta.sinks.RTADT_SOURCE,
        .ops = &driver_ops,
        .instance_size = @sizeOf(*microphone.Microphone),
    };
    try testing.expect(library.AddRtaDriver(&base.driver));
    // The board's own way in.
    const board_tags = [_]TagItem{
        .{ .tag = rta.tags.RTAA_Name, .data = @intFromPtr("Microphone") },
        .{},
    };
    const board = library.CreateSourceTagList("capture", &board_tags).?;

    const mic = try newMicrophone();
    defer testing.allocator.destroy(mic);
    var device = usb.USBDevice{ .speed = usbhc.USB_SPEED_FULL, .product = "C-Media USB Headphone Set" };
    // Its speaker's interface is no way in.
    try testing.expect(!microphone.prepare(mic, &base, &device, 1, &dumps.headset));
    try testing.expect(microphone.prepare(mic, &base, &device, 2, &dumps.headset));
    try testing.expectEqual(@as(u8, 10), mic.feature.?.unit);
    const source = microphone.makeSource(mic).?;
    try testing.expectEqual(source, mic.source.?);
    try testing.expectEqualStrings("C-Media USB Headphone Set", std.mem.span(source.node.name.?));
    try testing.expectEqual(@as(i8, 35), source.node.pri);
    try testing.expectEqual(source, library.NextSource(null).?);
    try testing.expectEqual(board, library.NextSource(source).?);
    try testing.expectEqual(@as(u32, 480), source.buffer_frames);
    try testing.expectEqual(@as(u32, 4), source.buffers);

    const first = library.NextSourceMode(source, null).?;
    try testing.expectEqualStrings("48000 Hz mono", std.mem.span(first.node.name.?));
    try testing.expectEqual(@as(u32, 48_000), first.rate);
    try testing.expectEqual(@as(u32, 1), first.channels);
    try testing.expectEqual(@as(u32, 16), first.bits);
    try testing.expectEqual(rta.AUDIOSIDES_MONO, first.sides);
    try testing.expect(first.flags & rta.sinks.AUDIOMF_DEFAULT != 0);
    try testing.expectEqual(first, source.mode.?);
    const second = library.NextSourceMode(source, first).?;
    try testing.expectEqualStrings("44100 Hz mono", std.mem.span(second.node.name.?));
    try testing.expectEqual(@as(u32, 44_100), second.rate);
    try testing.expect(second.flags & rta.sinks.AUDIOMF_DEFAULT == 0);
    try testing.expect(library.NextSourceMode(source, second) == null);

    // Given back while nothing records from it: at once, the microphone
    // told.
    library.DeleteSource(source);
    try testing.expect(mic.source == null);
    try testing.expectEqual(board, library.NextSource(null).?);
    library.DeleteSource(board);
    try testing.expect(library.RemRtaDriver(&base.driver));
    sys.CloseLibrary(@ptrCast(@alignCast(base.utility_base.?)));
    try rta_library.tearDownForTests(rb);
}

test "a webcam's microphone: two channels, a mode a setting; at high speed none that sends more often than every millisecond" {
    const rb = try rta_library.setUpForTests();
    defer kexec.deinit();
    const library: *RtaBase = @ptrCast(rb);
    const sys = kexec.SysBase.iface();
    var base: uac.Base = .{ .dev = .{}, .sys_base = sys };
    base.rta_base = library;
    base.utility_base = @ptrCast(sys.OpenLibrary(sdk.interface.utility.NAME, 1).?);
    base.driver = .{
        .node = .{ .name = uac.DRIVER_NAME },
        .type = rta.sinks.RTADT_SOURCE,
        .ops = &driver_ops,
        .instance_size = @sizeOf(*microphone.Microphone),
    };
    try testing.expect(library.AddRtaDriver(&base.driver));

    const mic = try newMicrophone();
    defer testing.allocator.destroy(mic);
    var device = usb.USBDevice{ .speed = usbhc.USB_SPEED_HIGH, .product = "HD Pro Webcam C920" };
    try testing.expect(microphone.prepare(mic, &base, &device, 3, &dumps.webcam));
    try testing.expect(mic.high_speed);
    const source = microphone.makeSource(mic).?;
    const names = [_][]const u8{ "32000 Hz stereo", "24000 Hz stereo", "16000 Hz stereo" };
    var mode = library.NextSourceMode(source, null);
    for (names) |name| {
        const each = mode.?;
        try testing.expectEqualStrings(name, std.mem.span(each.node.name.?));
        try testing.expectEqual(@as(u32, 2), each.channels);
        try testing.expectEqual(rta.AUDIOSIDES_LEFT_FIRST, each.sides);
        mode = library.NextSourceMode(source, each);
    }
    try testing.expect(mode == null);
    try testing.expectEqual(@as(u32, 32_000), source.mode.?.rate);
    library.DeleteSource(source);
    try testing.expect(mic.source == null);

    // Its endpoint every microframe: nothing the pipes carry.
    var often = dumps.webcam;
    var at: usize = 0;
    while (at + 7 <= often.len and often[at] != 0) : (at += often[at]) {
        if (often[at + 1] == d.USB_DT_ENDPOINT and often[at + 2] == 0x82) often[at + 6] = 1;
    }
    @memset(std.mem.asBytes(mic), 0);
    try testing.expect(!microphone.prepare(mic, &base, &device, 3, &often));
    // At full speed the same endpoint sends every millisecond.
    device.speed = usbhc.USB_SPEED_FULL;
    try testing.expect(microphone.prepare(mic, &base, &device, 3, &often));

    try testing.expect(library.RemRtaDriver(&base.driver));
    sys.CloseLibrary(@ptrCast(@alignCast(base.utility_base.?)));
    try rta_library.tearDownForTests(rb);
}
