// SPDX-License-Identifier: MPL-2.0
//! CreateBoard: A board for one output of a device, from the driver's
//! attach.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const RtgBase = @import("../rtg.zig").RtgBase;
const Private = _board.Private;
const registry = @import("../driver/_driver.zig");
const devices = @import("../device/_device.zig");
const _board = @import("_board.zig");
const flips = @import("../compose/_flip.zig");
const captures = @import("../capture/_capture.zig");

/// Makes a board for one output of a device.
///
/// SYNOPSIS:
/// ```zig
/// fn CreateBoard(rb: *RtgBase, driver: *rtg.RtgDriver, device: *rtg.RtgDevice, spec: *const rtg.RtgBoardSpec) ?*rtg.RtgBoard
/// ```
///
/// SINCE: 1.18. LVO -292.
///
/// INPUTS:
/// - `driver` - the driver that makes it: the one whose `attach` is
///   running for `device`.
/// - `device` - the device the board is an output of.
/// - `spec` - what the driver says of the board: its ops, what the output
///   is called, how many bytes of its own it keeps with the board, what
///   is true of it from the start, where its buffers come from, which
///   output of the device it is, how many bands its display reads by
///   itself (`direct_bands`), which axes its `mirror` turns and whether
///   it sends the colour range the settings ask for (`caps`), and
///   how many levels its backlight has (`brightness_steps`); for a board
///   with a connector, the pixel format its monitor's modes are made in,
///   and how many of its frames go by between two looks at a connector
///   that raises no interrupt (`look_frames`).
///   Read during the call and not kept; the label's string stays the
///   driver's.
///
/// RESULT:
/// The board, or null: when `driver` is not being offered `device`, and
/// without memory.
///
/// BEHAVIOR:
/// The board's handle and the driver's instance come from memory the
/// driver can read from its interrupts (`RTGDF_INTERNAL_INSTANCE`), the
/// instance cleared. The handle has the driver, the device, the ops, the
/// region and the flags of the description; the driver fills in the
/// rest - its modes (`AddBoardMode`), its info, and the region, the ops
/// and the bands its display reads where they were not known before the
/// hardware answered - before its `attach` answers. The board is on no list yet and has no name: it
/// joins the library's list once the `attach` has answered `RTGERR_OK`,
/// named after its driver and a number in the order the driver's boards
/// were made ("rgb.0"); on the list one that took over a running display
/// (`RTGBF_ADOPTED`) stands ahead of the others, and the firmware's
/// picture last. A board
/// comes up in no mode and showing nothing; `ShowBoard` is what puts a
/// picture up, and what its driver lights the output with.
///
/// How the board's picture reaches the glass follows from the
/// description. A display that reads the shown buffers itself says how
/// many bands it reads so. One with a picture of its own fills in
/// `update`, and the library composes that picture for it
/// (`ComposeLines`), with bands, an overlay and a pointer its driver
/// wrote none of. A board with both is shown direct for as long as
/// nothing lies over its picture; one with neither shows nothing.
///
/// An `attach` that fails after making a board deletes it (`DeleteBoard`);
/// one it leaves is freed by the library.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: called inside `attach`, with the device list's and the driver
///   list's locks held by the caller's task.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The board is the library's from when it joins the list, and is never
/// freed for a program; until then it is the driver's to delete. The
/// driver is one board more.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `DeleteBoard`, `AddBoardMode`, `BindRtgDrivers`, `AddRtgDevice`,
/// `NextBoard`
///
/// EXAMPLES:
/// ```zig
/// const board = rb.CreateBoard(driver, device, &.{ .ops = &ops, .instance_size = @sizeOf(Panel) }) orelse return rtg.errors.RTGERR_NO_MEMORY;
/// ```
pub fn CreateBoard(rb: *RtgBase, driver: *rtg.RtgDriver, device: *rtg.RtgDevice, spec: *const rtg.RtgBoardSpec) ?*rtg.RtgBoard {
    const sys = rb.sys_base;
    const of_device = devices.privateOf(device);
    // Only the driver the device is being offered to makes a board of it.
    if (of_device.offered_to != driver) return null;

    // A driver whose interrupts read its handle wants that handle in
    // memory it can read without queueing behind a display's own stream.
    const where = registry.memoryFor(driver.spec);
    const memory = sys.AllocVec(@sizeOf(Private), where) orelse return null;
    const private: *Private = @ptrCast(@alignCast(memory));
    private.* = .{};
    sys.InitSemaphore(&private.lock);
    sys.InitSemaphore(&private.compose.lock);
    const board = &private.board;
    flips.setUp(rb, board);
    captures.setUp(rb, board);

    board.node.type = .graphics;
    board.rtg_base = @ptrCast(rb);
    board.driver = driver;
    board.device = device;
    board.unit = spec.unit;
    board.ops = spec.ops;
    board.direct_bands = spec.direct_bands;
    board.region = spec.region;
    board.info.driver = driver.spec.name;
    board.info.id_string = driver.spec.id_string;
    board.info.label = spec.label;
    board.info.flags = spec.flags;
    board.info.brightness_steps = spec.brightness_steps;
    private.compose.turns = spec.caps & (rtg.boards.RTGBC_MIRROR_X | rtg.boards.RTGBC_MIRROR_Y);
    board.info.caps = spec.caps & rtg.boards.RTGBC_COLOR_RANGE;
    sys.NewList(&private.modes);
    private.monitor_format = spec.format;
    private.look_frames = spec.look_frames;
    sys.NewList(&board.bitmaps);

    if (spec.instance_size != 0) {
        board.instance = sys.AllocVec(spec.instance_size, where) orelse {
            sys.FreeVec(memory);
            return null;
        };
        board.instance_size = spec.instance_size;
    }

    driver.boards += 1;
    sys.AddTail(&of_device.boards, &private.device_link);
    return board;
}

// --- tests (host: ./zig build test) -----------------------------------------

const fixture = @import("../_testing.zig");
const std = fixture.std;
const testing = fixture.testing;

test "a board: its own name, its own instance, its driver and its device held" {
    const rb = try fixture.setUp();
    defer fixture.kexec.deinit();
    const fk = fixture.fakeOf(rb);

    const board = try fixture.makeBoard(rb);
    try testing.expectEqual(@as(u32, 1), fk.log.offered);
    try testing.expectEqual(@as(u32, 1), fk.log.created);
    try testing.expectEqual(@as(u32, 1), fk.driver.boards);
    try testing.expectEqual(@as(u32, 1), fk.driver.devices);
    // Named after its driver and a number, and the name is the library's.
    try testing.expectEqualStrings("fake.0", std.mem.span(board.node.name.?));
    try testing.expectEqual(board, fixture.base(rb).FindBoard("fake.0").?);
    try testing.expectEqual(board, fixture.base(rb).NextBoard(null).?);
    try testing.expect(fixture.base(rb).NextBoard(board) == null);
    // It is its device's first output, and says which device that is.
    try testing.expectEqual(fk.devices[0].?, board.device.?);
    try testing.expectEqual(fk.driver, board.device.?.driver.?);
    try testing.expectEqual(@as(u32, 0), board.unit);
    // The driver's data is its own, and the library cleared it.
    const instance: *fixture.fake.Instance = @ptrCast(@alignCast(board.instance.?));
    try testing.expectEqual(fixture.fake.instance_pattern, instance.pattern);
    // What it can do is what it filled in, and nothing else.
    var info: rtg.RtgBoardInfo = .{};
    _ = fixture.base(rb).GetBoardInfo(board, &info, @sizeOf(rtg.RtgBoardInfo));
    try testing.expect(info.caps & rtg.boards.RTGBC_FILL_RECT != 0);
    try testing.expect(info.caps & rtg.boards.RTGBC_BLIT_TEMPLATE == 0);
    try testing.expectEqual(@as(u32, 3), info.modes);
    try testing.expectEqualStrings("fake.0", std.mem.span(info.name.?));
    try testing.expectEqualStrings("panel.0", std.mem.span(info.device.?));
    try testing.expectEqualStrings("Fake 0", std.mem.span(info.label.?));

    fixture.driverBase(rb).DeleteBoard(board);
    try testing.expectEqual(@as(u32, 1), fk.log.destroyed);
    try testing.expectEqual(@as(u32, 0), fk.driver.boards);
    try testing.expect(fixture.base(rb).NextBoard(null) == null);
    // The device is still the driver's, with no board of it left.
    try testing.expectEqual(@as(u32, 1), fk.driver.devices);
    try fixture.tearDown(rb);
}

test "boards are numbered as they are made, and one that was not made takes no number" {
    const rb = try fixture.setUp();
    defer fixture.kexec.deinit();
    const fk = fixture.fakeOf(rb);

    const first = try fixture.makeBoard(rb);
    try testing.expectEqualStrings("fake.0", std.mem.span(first.node.name.?));
    fk.create_answer = rtg.errors.RTGERR_NO_DISPLAY;
    try testing.expect(fixture.fake.makeBoard(fk) == null);
    fk.create_answer = rtg.errors.RTGERR_OK;
    const second = try fixture.makeBoard(rb);
    try testing.expectEqualStrings("fake.1", std.mem.span(second.node.name.?));
    try testing.expectEqual(second.node.name, second.info.name);

    fixture.driverBase(rb).DeleteBoard(second);
    fixture.driverBase(rb).DeleteBoard(first);
    try fixture.tearDown(rb);
}
