// SPDX-License-Identifier: MIT
//! Host tests of uac.device's outputs: what a speaker's sink counts as
//! underruns - the time the endpoint went without, in whole buffers, as
//! rta.library counts an output's buffers played again. The bus is not
//! here: the transfers' answers are given by hand.

const std = @import("std");
const sdk = @import("sdk");
const rta = sdk.rta;
const uac = @import("../uac.zig");

const testing = std.testing;

test "a speaker's gaps are its underruns in whole buffers, the rest carried, so the count keeps up with the time" {
    // Ten milliseconds a buffer at 48 kHz.
    var sink: rta.AudioSink = .{};
    sink.buffer_frames = 480;
    var carried: u32 = 0;

    // Following on, and a packet lost in its own buffer's time: nothing.
    uac.countGap(&carried, &sink, 0);
    try testing.expectEqual(@as(u32, 0), sink.underruns);

    // Ten frames without: a buffer.
    uac.countGap(&carried, &sink, 10);
    try testing.expectEqual(@as(u32, 1), sink.underruns);
    try testing.expectEqual(@as(u32, 0), carried);

    // Four, then three, then three: the third makes the buffer whole.
    uac.countGap(&carried, &sink, 4);
    uac.countGap(&carried, &sink, 3);
    try testing.expectEqual(@as(u32, 1), sink.underruns);
    try testing.expectEqual(@as(u32, 7 * 48), carried);
    uac.countGap(&carried, &sink, 3);
    try testing.expectEqual(@as(u32, 2), sink.underruns);
    try testing.expectEqual(@as(u32, 0), carried);

    // A long one: 125 ms is twelve buffers and 5 ms over.
    uac.countGap(&carried, &sink, 125);
    try testing.expectEqual(@as(u32, 14), sink.underruns);
    try testing.expectEqual(@as(u32, 5 * 48), carried);

    // An hour of gaps of 7 ms, one every 100 ms: 36000 of them, 252 s
    // without, which is 25200 buffers - none lost or gained.
    sink.underruns = 0;
    carried = 0;
    for (0..36_000) |_| uac.countGap(&carried, &sink, 7);
    try testing.expectEqual(@as(u32, 25_200), sink.underruns);
    try testing.expectEqual(@as(u32, 0), carried);
}
