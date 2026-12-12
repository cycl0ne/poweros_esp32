# rtg.library

rtg.library's functions for drivers: what a display's or a bus's
driver calls, as the library's second interface. The base is the one
OpenLibrary("rtg.library", 1) answers, seen as an RtgDriverBase; its
slots follow those of the programs' interface, sdk/fd/rtg_lib.fd, in
the one jump table.

Generated from the source by `./zig build autodoc`.

## Index

- [AddBoardMode](#addboardmode) - Adds a mode to a board's list.
- [AddRtgDevice](#addrtgdevice) - Makes a device from tags and offers it to the drivers.
- [AddRtgDriver](#addrtgdriver) - Puts a driver's description on the library's list.
- [BuildAviInfoFrame](#buildaviinfoframe) - Builds the AVI infoframe a link sends with a mode of given timings.
- [CloseTransport](#closetransport) - Gives a bus back.
- [ComposeLines](#composelines) - Fetches the pixels of a rectangle of a board's picture, as the library composes it.
- [CreateBoard](#createboard) - Makes a board for one output of a device.
- [DeleteBoard](#deleteboard) - Gives a board back: stops it and frees everything it held.
- [FindStandardTimings](#findstandardtimings) - Looks up the timings a standard gives a picture of a size at a refresh.
- [FrameDone](#framedone) - Says that a frame of a board's display ended.
- [GetMonitorControl](#getmonitorcontrol) - Asks a monitor for one of its own controls over its DDC.
- [GetRtgTagData](#getrtgtagdata) - Returns a tag's data from a list, or a default.
- [HdmiAudioClock](#hdmiaudioclock) - Works out N and CTS for a link's sound: the two numbers a monitor rebuilds the sample clock from.
- [MonitorChanged](#monitorchanged) - Has a board's connector looked at again.
- [OpenTransport](#opentransport) - Opens the bus a device is reached over.
- [ReadTimingTags](#readtimingtags) - Reads the generic timing tags of a list into a structure.
- [RemRtgDevice](#remrtgdevice) - Takes away a device `AddRtgDevice` made.
- [RemRtgDriver](#remrtgdriver) - Takes a driver off the library's list and frees it.
- [RtgDelay](#rtgdelay) - Waits `micros` microseconds.
- [RunPanelSequence](#runpanelsequence) - Sends a panel's bring-up, step by step, each with its wait.
- [RxParam](#rxparam) - Sends a command and reads bytes back from the part on a bus.
- [SetMonitorControl](#setmonitorcontrol) - Sets one of a monitor's own controls over its DDC.
- [TxColor](#txcolor) - Sends a command and a run of pixels to the part on a bus.
- [TxParam](#txparam) - Sends a command and its parameters to the part on a bus.

## AddBoardMode

Adds a mode to a board's list.

**SYNOPSIS**

```zig
fn AddBoardMode(rb: *RtgBase, board: *rtg.RtgBoard, timings: *const rtg.RtgTimings, format: u32, flags: u32) u32
```

**SINCE**

1.19. LVO -316.

**INPUTS**

- `board` - the board, one of the caller's own.
- `timings` - the mode's timings: its picture's size, and where the
  display has a clock, the clock and the blanking. Copied.
- `format` - the pixel format the board shows the mode in, as a number.
- `flags` - `RTGMF_DEFAULT` for the mode the board comes up in,
  `RTGMF_TURNED` for a picture that lies on the panel a quarter turn
  round.

**RESULT**

The mode's number, from 1; 0 for timings whose picture is empty, for a
format this build does not know, and without memory.

**BEHAVIOR**

The library makes the mode: its name is its size ("1024x600") - with
the refresh behind it where the board has that size at more than one -
its refresh is what the timings come to, 0 where they have no clock,
and its number is the next the board has not used. The list is kept
with the larger picture first. The first mode added is the board's
default until one is added with `RTGMF_DEFAULT`. A mode added again -
the same size, format, refresh and turn as one this call added - is
that one: it takes the timings handed over and keeps its number.

On a board with a connector (`detect`) the modes are what the monitor
names, made by the library; the ones added with this call are the
board's own, which stand while no monitor is there or the one there
names none the board can make. One of the same figures as a mode the
monitor names is a mode of its own, with a number of its own, and
while the monitor names modes its default stays the board's.

A row of a buffer of the mode is as long as `AllocBitMap` makes one:
the width in the format, rounded up to what the board's display memory
is aligned to. It is set once the board has joined the list, so a
driver that needs the figure in its `attach` works it out from its own
region.

**CONTEXT**

- Waits: while another task holds the board's lock.
- Interrupts: no.
- Locks: takes the board's lock. No spinlock may be held.
- Process: a Task will do. A driver calls it in its `attach`.

**OWNERSHIP**

The mode is the library's and goes with the board. Nothing is kept of
`timings`.

**BUGS**

None known.

**SEE ALSO**

`ReadTimingTags`, `GetBoardModes`, `CreateBoard`

**EXAMPLES**

```zig
var timings: rtg.RtgTimings = .{};
if (!rb.ReadTimingTags(tag_list, &timings)) return rtg.errors.RTGERR_BAD_TAGS;
_ = rb.AddBoardMode(board, &timings, @intFromEnum(rtg.PixelFormat.rgb565), rtg.modes.RTGMF_DEFAULT);
```

## AddRtgDevice

Makes a device from tags and offers it to the drivers.

**SYNOPSIS**

```zig
fn AddRtgDevice(rb: *RtgBase, tag_list: ?[*]const TagItem) ?*rtg.RtgDevice
```

**SINCE**

1.18. LVO -300.

**INPUTS**

- `tag_list` - what the device is, in the tags a panel part of the
  board's list has: `PART_Chip`, `PART_Bus`, `PART_ChipName`, and the
  `RTGA_` tags its driver reads. Read for as long as the device lives.

**RESULT**

The device, or null without memory. It is answered whether a driver
took it or not: `device.driver` says.

**BEHAVIOR**

For hardware the library cannot find by itself - a display that is
neither a panel of the board's list nor a function on PCI, and the
tests' own. The device joins the list as one of the part kind, named
`panel.` and the next number, and is offered at once as
`BindRtgDrivers` offers one: to the drivers whose table names it, the
closest first. The boards its driver makes join the library's list.

**CONTEXT**

- Waits: yes. A driver brings its hardware up in its `attach`.
- Interrupts: no.
- Locks: takes the device list's lock, and inside it the driver
  list's and the board list's. No spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The device is the library's until `RemRtgDevice`. The tags stay the
caller's and are kept valid until then.

**BUGS**

None known.

**SEE ALSO**

`RemRtgDevice`, `BindRtgDrivers`, `CreateBoard`

**EXAMPLES**

```zig
const device = rb.AddRtgDevice(&found_tags) orelse return error.NoMemory;
```

## AddRtgDriver

Puts a driver's description on the library's list.

**SYNOPSIS**

```zig
fn AddRtgDriver(rb: *RtgBase, spec: *const rtg.RtgDriverSpec, seg_list: ?*anyopaque) ?*rtg.RtgDriver
```

**SINCE**

1.0. LVO -264.

**INPUTS**

- `spec` - the driver's description: its name, what it makes and the
  operations the library calls. It stays where it is and is read there
  for as long as the driver is on the list.
- `seg_list` - the segments of a driver that was loaded from a file,
  kept in the node; null for one in ROM.

**RESULT**

The driver's node, or null: for operations that fill in neither
`attach` nor `create_transport`, for a name already on the list, and
without memory.

**BEHAVIOR**

The library makes the node and, in the same block behind it, the
`state_size` bytes the description asks for, cleared; `state` is null
for a driver that asks for none. The node carries what a driver needs
to work: exec, this library as a driver calls it, and
expansion.library where the machine has it. The block is in internal
memory for a driver whose interrupts read it
(`RTGDF_INTERNAL_INSTANCE`). The list is kept by the descriptions'
priority, so of two that name a device as closely the more wanted is
asked first. A driver that can take no device and make no bus would
sit on the list answering nothing, so it is refused.

The library calls this itself for every driver in the ROM, at its
init; a test calls it for its own driver. No device is offered to the
driver by this call: `BindRtgDrivers` offers the ones no driver has.

**CONTEXT**

- Waits: yes, while another task holds the driver list.
- Interrupts: no. It may wait.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

The node and the state are the library's, freed by `RemRtgDriver`. The
description stays its module's.

**BUGS**

None known.

**SEE ALSO**

`RemRtgDriver`, `BindRtgDrivers`, `GetRtgDrivers`

**EXAMPLES**

```zig
const driver = rb.AddRtgDriver(&my_spec, null) orelse return error.DriverRefused;
```

## BuildAviInfoFrame

Builds the AVI infoframe a link sends with a mode of given timings.

**SYNOPSIS**

```zig
fn BuildAviInfoFrame(_: *RtgBase, timings: *const rtg.RtgTimings, flags: u32, into: [*]u8) u32
```

**SINCE**

1.33. LVO -336.

**INPUTS**

- `timings` - the mode's timings: its picture's size and its number
  (`vic`), 0 for a mode that has none.
- `flags` - `RTGAVI_IT` for a computer's picture, `RTGAVI_RANGE_LIMITED`
  or `RTGAVI_RANGE_FULL` to say the RGB range, `RTGAVI_NO_VIC` to
  leave the mode's number out.
- `into` - room for `RTG_AVI_BYTES` bytes.

**RESULT**

The bytes written: `RTG_AVI_BYTES`.

**BEHAVIOR**

The frame is what HDMI names the picture to a monitor with: byte 0
its type (0x82), byte 1 its version (2), byte 2 the length of what
follows the checksum (13), byte 3 the checksum, which brings the sum
of all seventeen to 0, and then the thirteen bytes.

It says RGB with the active part the whole picture; the picture's
aspect - 4:3 for the modes numbered 1, 2 and 17, 16:9 for 3 and 18,
which have one shape under two numbers, and else the shape of the
picture itself where it is 4:3 or 16:9, none otherwise; and the
mode's number. With `RTGAVI_IT` it says a computer's picture, shown
whole. With a range flag it says the range, which a monitor that
lets it be chosen follows; without one the monitor takes its own for
the mode.

How the frame reaches the monitor - a packet buffer, a register a
byte - is the driver's.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. `into` is the caller's.

**BUGS**

None known.

**SEE ALSO**

`HdmiAudioClock`, `FindStandardTimings`

**EXAMPLES**

```zig
var frame: [rtg.RTG_AVI_BYTES]u8 = undefined;
_ = rb.BuildAviInfoFrame(&timings, rtg.RTGAVI_IT | rtg.RTGAVI_RANGE_FULL, &frame);
```

## CloseTransport

Gives a bus back.

**SYNOPSIS**

```zig
fn CloseTransport(rb: *RtgBase, io: ?*rtg.RtgTransport) void
```

**SINCE**

1.18. LVO -312.

**INPUTS**

- `io` - the bus, as `OpenTransport` answered it. Null does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

The bus's driver's `destroy` is called, the bus leaves the library's
list, and its handle and instance are freed. Whoever opened it sends
nothing over it any more: a board's driver closes its bus when its
bring-up fails, and from its board's `destroy`.

**CONTEXT**

- Waits: yes, while another task holds the board list, and if the
  bus's driver does.
- Interrupts: no. The driver may wait on its bus.
- Locks: takes the board list's lock. No spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The bus is gone; its driver is one bus less.

**BUGS**

None known.

**SEE ALSO**

`OpenTransport`

**EXAMPLES**

```zig
rb.CloseTransport(io);
```

## ComposeLines

Fetches the pixels of a rectangle of a board's picture, as the library composes it.

**SYNOPSIS**

```zig
fn ComposeLines(rb: *RtgBase, board: *rtg.RtgBoard, area: *const rtg.RtgRect, into: [*]u8, pitch: u32) i32
```

**SINCE**

1.24. LVO -332.

**INPUTS**

- `board` - the board: one of the caller's own, whose display has a
  picture of its own (`update`).
- `area` - the rectangle, in the display's coordinates - the
  picture's own, mirrored where the library mirrors the picture -
  wholly inside the display in the mode the board is shown in: the
  rectangle `update` was handed, as it is.
- `into` - where the pixels go, the rectangle's top left first:
  `area.height` rows of `area.width` pixels in the mode's format.
- `pitch` - bytes from one row of `into` to the next; at least a row
  of the rectangle.

**RESULT**

`RTGERR_OK`; `RTGERR_BAD_ARG` for a rectangle that is empty or not
wholly inside the display; `RTGERR_BAD_FORMAT` in a mode whose pixels
are not whole bytes, and on a board that was never shown.

**BEHAVIOR**

Each line of the rectangle comes from the band that covers it - the
buffer's row that far below the band's origin, its first row for a
repeating band - and is black where no band does, as on a board that
shows nothing. A band whose buffer is not the display's width comes
scaled, by the ratio of the two widths both ways, its neighbouring
pixels mixed where that is no whole number; a line whose row the
buffer has not got is black. Over that the overlay is laid, and over
both the pointer where it is shown: each a masked copy of the part of
its image inside the rectangle. An image the board lays itself
(`RtgPointerOps`, `RtgOverlayOps`) is not laid here.

A picture the library mirrors (`MirrorBoard`, an axis the board's
own hardware does not turn) comes mirrored: its rows the other way
round, each row turned round. On a board that is blank or asleep
(`SetBoardPower`) every pixel is black.

It is what a driver calls from its `update`, for the rectangle it was
handed, and from its `show` for the whole display when the board is
shown without `RTGSHOW_DIRECT`: the bands of that show are in place
then. The pixels may go straight into the display's own memory or
into a block the driver sends.

**CONTEXT**

- Waits: for the board's compose lock, where the caller does not hold
  it; inside `update` and `show` it does.
- Interrupts: no.
- Locks: takes the board's compose lock, which nests for the task
  that holds it.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. `into` is the caller's.

**BUGS**

None known.

**SEE ALSO**

`CreateBoard`, `RefreshRect`, `SetBoardPointer`, `ShowBoard`

**EXAMPLES**

```zig
// update: the rectangle straight into the display's own frame.
fn update(board: *rtg.RtgBoard, area: *const rtg.RtgRect) callconv(.c) i32 {
    const screen = screenOf(board);
    const at = screen.frame + @as(usize, @intCast(area.y)) * screen.pitch + @as(usize, @intCast(area.x)) * 4;
    return screen.rtg_base.ComposeLines(board, area, at, screen.pitch);
}
```

## CreateBoard

Makes a board for one output of a device.

**SYNOPSIS**

```zig
fn CreateBoard(rb: *RtgBase, driver: *rtg.RtgDriver, device: *rtg.RtgDevice, spec: *const rtg.RtgBoardSpec) ?*rtg.RtgBoard
```

**SINCE**

1.18. LVO -292.

**INPUTS**

- `driver` - the driver that makes it: the one whose `attach` is
  running for `device`.
- `device` - the device the board is an output of.
- `spec` - what the driver says of the board: its ops, what the output
  is called, how many bytes of its own it keeps with the board, what
  is true of it from the start, where its buffers come from, which
  output of the device it is, how many bands its display reads by
  itself (`direct_bands`), which axes its `mirror` turns and whether
  it sends the colour range the settings ask for (`caps`), and
  how many levels its backlight has (`brightness_steps`); for a board
  with a connector, the pixel format its monitor's modes are made in,
  and how many of its frames go by between two looks at a connector
  that raises no interrupt (`look_frames`).
  Read during the call and not kept; the label's string stays the
  driver's.

**RESULT**

The board, or null: when `driver` is not being offered `device`, and
without memory.

**BEHAVIOR**

The board's handle and the driver's instance come from memory the
driver can read from its interrupts (`RTGDF_INTERNAL_INSTANCE`), the
instance cleared. The handle has the driver, the device, the ops, the
region and the flags of the description; the driver fills in the
rest - its modes (`AddBoardMode`), its info, and the region, the ops
and the bands its display reads where they were not known before the
hardware answered - before its `attach` answers. The board is on no list yet and has no name: it
joins the library's list once the `attach` has answered `RTGERR_OK`,
named after its driver and a number in the order the driver's boards
were made ("rgb.0"); on the list one that took over a running display
(`RTGBF_ADOPTED`) stands ahead of the others, and the firmware's
picture last. A board
comes up in no mode and showing nothing; `ShowBoard` is what puts a
picture up, and what its driver lights the output with.

How the board's picture reaches the glass follows from the
description. A display that reads the shown buffers itself says how
many bands it reads so. One with a picture of its own fills in
`update`, and the library composes that picture for it
(`ComposeLines`), with bands, an overlay and a pointer its driver
wrote none of. A board with both is shown direct for as long as
nothing lies over its picture; one with neither shows nothing.

An `attach` that fails after making a board deletes it (`DeleteBoard`);
one it leaves is freed by the library.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: called inside `attach`, with the device list's and the driver
  list's locks held by the caller's task.
- Process: a Task will do.

**OWNERSHIP**

The board is the library's from when it joins the list, and is never
freed for a program; until then it is the driver's to delete. The
driver is one board more.

**BUGS**

None known.

**SEE ALSO**

`DeleteBoard`, `AddBoardMode`, `BindRtgDrivers`, `AddRtgDevice`,
`NextBoard`

**EXAMPLES**

```zig
const board = rb.CreateBoard(driver, device, &.{ .ops = &ops, .instance_size = @sizeOf(Panel) }) orelse return rtg.errors.RTGERR_NO_MEMORY;
```

## DeleteBoard

Gives a board back: stops it and frees everything it held.

**SYNOPSIS**

```zig
fn DeleteBoard(rb: *RtgBase, board: ?*rtg.RtgBoard) void
```

**SINCE**

1.0. LVO -296.

**INPUTS**

- `board` - the board, as `CreateBoard` answered it. Null does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

A driver's call, for two cases. An `attach` that fails after it made a
board deletes it: the board has not joined the list, the driver has
given back what it took for it, and the handle and the instance are
freed - its `destroy` is not called. And a driver that is being removed
deletes its boards, which only a test's driver is: a program is never
handed a board that goes away.

A board on the list that a task still waits for a frame of
(`WaitVBlank`) is refused - it stays on the list, which is how a
caller sees it - and nothing of it is touched: the waiter would be
left linked into a list that is freed. So is one with a video layer
or a capture still open (`CloseVideoLayer`, `CloseDisplayCapture`
first). Otherwise it is taken off the display first, then every buffer
it still has is freed, the driver's `destroy` is called, and the board
leaves the list and its device. The driver is one board less.

**CONTEXT**

- Waits: yes, while another task holds the board list, and if the
  driver does.
- Interrupts: no. The driver may wait on its bus.
- Locks: no spinlock may be held: a driver may wait.
- Process: a Task will do.

**OWNERSHIP**

The board, its buffers and its display memory are gone.

**BUGS**

The answer of taking the board off the display is not looked at: one
whose driver refuses to show nothing has its buffers freed and its
driver's `destroy` called all the same.

**SEE ALSO**

`CreateBoard`, `RemRtgDevice`, `RemRtgDriver`

**EXAMPLES**

```zig
rb.DeleteBoard(board);
```

## FindStandardTimings

Looks up the timings a standard gives a picture of a size at a refresh.

**SYNOPSIS**

```zig
fn FindStandardTimings(_: *RtgBase, width: u32, height: u32, refresh_hz: u32, timings: *rtg.RtgTimings) bool
```

**SINCE**

1.20. LVO -328.

**INPUTS**

- `width` - the picture's width in pixels.
- `height` - its height in lines.
- `refresh_hz` - frames a second, to the nearest: 60 for 59.94.
- `timings` - where the timings go.

**RESULT**

True, and `timings` filled in. False, and `timings` left as it was,
for a size at a refresh the library has no standard timing of.

**BEHAVIOR**

The timings are those a monitor means when it names a mode without
its timing: CEA-861's for the modes it numbers - the number is in
`vic` - and VESA's for the sizes it times, each with its pixel clock,
porches, sync pulses and their polarity. It is the table the library
makes a monitor's modes of, so a driver that measured a picture, or
has one size to bring up without a monitor's word, has the standard's
figures for it.

**CONTEXT**

- Waits: no.
- Interrupts: safe: it reads a constant table.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`AddBoardMode`, `ReadTimingTags`

**EXAMPLES**

```zig
var timings: rtg.RtgTimings = .{};
if (!rb.FindStandardTimings(1920, 1080, 60, &timings)) return rtg.errors.RTGERR_BAD_MODE;
```

## FrameDone

Says that a frame of a board's display ended.

**SYNOPSIS**

```zig
fn FrameDone(rb: *RtgBase, board: *rtg.RtgBoard) void
```

**SINCE**

1.22. LVO -272.

**INPUTS**

- `board` - the board whose display ended a frame: one of the
  caller's own.

**RESULT**

Nothing.

**BEHAVIOR**

The frame is counted (`RtgBoardStats.blanks`), and every task that
waits for frames of the board (`WaitVBlank`) is counted one frame on
and signalled when its count is reached. From the first call on the
board is one that says its frames (`RTGBC_VBLANK`): a wait is for
them, with a limit, and no longer by the clock.

A driver calls it once a frame, from the interrupt that says the
frame ended - the blanking's, or the one that starts the next
picture. A driver without such an interrupt does not call it, and
its board is waited for by the clock.

On a board whose connector is looked at by its frames
(`RtgBoardSpec.look_frames`), every so many frames the library is
asked to look at it, as `MonitorChanged` asks.

**CONTEXT**

- Waits: no.
- Interrupts: yes. That is where it is called.
- Locks: none taken. The count and the walk of the waiters are inside
  Disable, which an interrupt is in already; a look is asked for with
  a flag and a signal.
- Process: any, or none.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`WaitVBlank`, `GetBoardStats`, `MonitorChanged`

**EXAMPLES**

```zig
// The frame interrupt's server.
panel.rtg_base.FrameDone(panel.board);
```

## GetMonitorControl

Asks a monitor for one of its own controls over its DDC.

**SYNOPSIS**

```zig
fn GetMonitorControl(rb: *RtgBase, code: u32, transfer: *utility.Hook, value: *u32, most: *u32) i32
```

**SINCE**

1.44. LVO -352.

**INPUTS**

- `code` - the control, by MCCS's code: `RTGVCP_BRIGHTNESS`,
  `RTGVCP_CONTRAST` or another below 256.
- `transfer` - the driver's hook, called with null as its object and
  an `RtgDdcTransfer` as its message for each transfer on the bus: the
  question written, then the answer read. It answers `RTGERR_OK` once
  the bytes went or came, `RTGERR_IO` where the monitor did not
  answer.
- `value` - where the control's value goes.
- `most` - where its largest value goes.

**RESULT**

`RTGERR_OK`, and both written. `RTGERR_NOT_SUPPORTED` for a control
the monitor says it has not got, or one whose largest value it says
is 0. `RTGERR_IO` where its answer is not one DDC/CI answers with -
a monitor that is not ready, a checksum that does not add up, an
answer about another control. `RTGERR_BAD_ARG` for a code past 255.
Otherwise what the hook answered. Neither is written but on
`RTGERR_OK`.

**BEHAVIOR**

The question is five bytes written to the monitor at 0x37: the host's
address, the length, the opcode, the control and the checksum. The
monitor is given 40 ms to answer (`RtgDelay`), and its eleven bytes
are read: the length, the reply's opcode, whether it has the
control, the control, its kind, its largest value and its value, each
high byte first, and the checksum.

**CONTEXT**

- Waits: yes, the 40 ms, and as long as the hook does.
- Interrupts: no.
- Locks: no spinlock may be held; the driver keeps other talk on the
  bus away, its own lock held around the call.
- Process: a Task will do.

**OWNERSHIP**

The transfers live on this call's stack, for the hook's call alone.

**NOTES**

A monitor that does not take DDC/CI at all - or has it switched off
in its own menu - answers nothing, and the hook says `RTGERR_IO`.

**BUGS**

None known.

**SEE ALSO**

`SetMonitorControl`, `RtgDelay`

**EXAMPLES**

```zig
fn transfer(hook: *utility.Hook, _: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const port: *Port = @ptrCast(@alignCast(hook.data.?));
    const move: *const rtg.RtgDdcTransfer = @ptrCast(@alignCast(message.?));
    const done = port.i2c(move.address, move.read != 0, move.bytes.?[0..move.count]);
    return @bitCast(@as(isize, if (done) rtg.errors.RTGERR_OK else rtg.errors.RTGERR_IO));
}

var hook: utility.Hook = .{ .entry = &transfer, .data = port };
var value: u32 = 0;
var most: u32 = 0;
const code = rb.GetMonitorControl(rtg.modes.RTGVCP_BRIGHTNESS, &hook, &value, &most);
```

## GetRtgTagData

Returns a tag's data from a list, or a default.

**SYNOPSIS**

```zig
fn GetRtgTagData(rb: *RtgBase, tag_value: Tag, default_value: usize, tag_list: ?[*]const TagItem) usize
```

**SINCE**

1.0. LVO -288.

**INPUTS**

- `tag_value` - the tag.
- `default_value` - what to answer when the list does not have it.
- `tag_list` - the list.

**RESULT**

The first matching item's data, or `default_value`.

**BEHAVIOR**

utility.library's `GetTagData`, here so a driver need open nothing but
this library.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself: it reads the list.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`CreateBoard`, `AddRtgDevice`

**EXAMPLES**

```zig
const hz = rb.GetRtgTagData(MY_Clock, 12_000_000, tags);
```

## HdmiAudioClock

Works out N and CTS for a link's sound: the two numbers a monitor rebuilds the sample clock from.

**SYNOPSIS**

```zig
fn HdmiAudioClock(_: *RtgBase, pixel_clock_hz: u32, sample_rate: u32, n: *u32, cts: *u32) bool
```

**SINCE**

1.33. LVO -340.

**INPUTS**

- `pixel_clock_hz` - the link's clock: the mode's pixel clock, with
  eight bits a colour.
- `sample_rate` - samples a second.
- `n` - where N goes.
- `cts` - where CTS goes.

**RESULT**

True, and both written. False for a clock or a rate of 0: nothing is
written.

**BEHAVIOR**

A link carries no sample clock: the monitor makes one from the link's
own, by two numbers sent with the sound, so that 128 times the sample
rate is the link's clock times N over CTS. N is the rate's own, as
HDMI names it: 4096 for 32000 Hz, 6272 for 44100, 6144 for 48000,
and as many times that for a rate that is a multiple of one of them;
for any other rate, 128 times the rate over 1000. CTS is the link's
clock times N over 128 times the rate, rounded down - with 6144 at
48000 Hz, the clock in kilohertz.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`BuildAviInfoFrame`

**EXAMPLES**

```zig
var n: u32 = 0;
var cts: u32 = 0;
if (!rb.HdmiAudioClock(timings.pixel_clock_hz, 48_000, &n, &cts)) return;
```

## MonitorChanged

Has a board's connector looked at again.

**SYNOPSIS**

```zig
fn MonitorChanged(rb: *RtgBase, board: *rtg.RtgBoard) void
```

**SINCE**

1.20. LVO -324.

**INPUTS**

- `board` - the board at whose connector something happened: one of
  the caller's own, whose ops fill in `detect`.

**RESULT**

Nothing.

**BEHAVIOR**

The board is marked and the library's monitor task woken; the call
does no more. The task then asks the board's `detect`, keeps what the
monitor now there says of itself, and makes the board's modes again
of the timings it names that the board's `check_mode` takes - a mode
of the figures of one the board had keeps that mode's number. A board
that shows is handed the mode it is in and what it shows again
(`show`), with the timings the new monitor gives it, where the new
list has that mode; where it has not, what it showed is shown in the
mode the new monitor prefers, scaled by the widths, on a board that
scales its bands (`RTGBC_SCALE_BANDS`). A board that does not, or
whose driver refuses that mode or cannot bring the link up again for
the mode it is in, stays in that mode, showing what it showed, until
a monitor that has the mode comes or it is shown in another. The
board's `changes` are raised and the tasks that asked are told
(`AddRtgNotify`). Where `detect` senses a monitor it cannot read yet
(`RtgDetect.again`) and no frames look at the connector, the task
looks again by itself: a quarter of a second later, then twice as long
after each look, six times at most.

A driver calls it from its hot-plug interrupt, or from a task of its
own that looks at the port. Several calls before the task has looked
are one look, and a look that finds what the last one found - the same
monitor, or none still - changes nothing: a driver whose connector has
no interrupt may call it now and then, or have FrameDone ask for a
look every so many frames (`RtgBoardSpec.look_frames`), whose looks
then settle while the board shows. On a board without `detect` it
does nothing.

**CONTEXT**

- Waits: no.
- Interrupts: yes: a flag is written and a waitable signalled.
- Locks: none taken.
- Process: any, or none.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`GetBoardMonitor`, `AddRtgNotify`, `AddBoardMode`

**EXAMPLES**

```zig
// The hot-plug line's interrupt.
rb.MonitorChanged(board);
```

## OpenTransport

Opens the bus a device is reached over.

**SYNOPSIS**

```zig
fn OpenTransport(rb: *RtgBase, driver: *rtg.RtgDriver, device: *rtg.RtgDevice) ?*rtg.RtgTransport
```

**SINCE**

1.18. LVO -308.

**INPUTS**

- `driver` - the driver that asks: the one that has `device`, or is
  being offered it.
- `device` - the device on the bus.

**RESULT**

The bus, or null: when `driver` neither has the device nor is being
offered it, for a bus no transport driver's table names, without
memory, and when no transport driver could make it.

**BEHAVIOR**

A panel on a bus is two drivers: one for the panel, which takes the
device, and one for the bus. The transport drivers whose table names
the device - its bus, most often - are asked in turn, the closest
first, to make the bus from the device's tags (`create_transport`):
the pads, the clock and the framing are tags of the part. The first
that answers `RTGERR_OK` has made it. The handle and the driver's
instance come from memory the bus's driver can read from its
interrupts. The panel's driver talks over the bus with `TxParam`,
`TxColor` and `RxParam`.

**CONTEXT**

- Waits: yes, while another task holds the driver list or the board
  list, and if the bus's driver does.
- Interrupts: no.
- Locks: takes the driver list's lock and the board list's. No
  spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The bus is the caller's until `CloseTransport`. Its driver is one bus
more.

**BUGS**

None known.

**SEE ALSO**

`CloseTransport`, `TxParam`, `TxColor`, `RxParam`

**EXAMPLES**

```zig
const io = rb.OpenTransport(driver, device) orelse return rtg.errors.RTGERR_NO_DISPLAY;
```

## ReadTimingTags

Reads the generic timing tags of a list into a structure.

**SYNOPSIS**

```zig
fn ReadTimingTags(rb: *RtgBase, tag_list: ?[*]const TagItem, timings: *rtg.RtgTimings) bool
```

**SINCE**

1.19. LVO -320.

**INPUTS**

- `tag_list` - a device's tags.
- `timings` - where the timings go.

**RESULT**

True, and `timings` filled in. False, and `timings` left as it was,
for a list without `RTGA_Width` or `RTGA_Height`, and for one that
names a pixel clock and lacks a sync pulse.

**BEHAVIOR**

`RTGA_Width` and `RTGA_Height` are the picture; `RTGA_PixelClock` the
clock; `RTGA_HSyncPulse`, `RTGA_HBackPorch`, `RTGA_HFrontPorch` and
the three for the vertical the blanking; `RTGA_TimingFlags` the
`RTGTM_*` flags. A tag that is not there reads as 0. A list with no
clock is a display that has none - a controller behind a bus - and
needs no more than its size; one with a clock is a panel that is
streamed its picture, and a panel without a sync pulse is not one.

**CONTEXT**

- Waits: no.
- Interrupts: safe in itself: it reads the list.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`AddBoardMode`, `GetRtgTagData`

**EXAMPLES**

```zig
var timings: rtg.RtgTimings = .{};
if (!rb.ReadTimingTags(tag_list, &timings)) return rtg.errors.RTGERR_BAD_TAGS;
```

## RemRtgDevice

Takes away a device `AddRtgDevice` made.

**SYNOPSIS**

```zig
fn RemRtgDevice(rb: *RtgBase, device: ?*rtg.RtgDevice) void
```

**SINCE**

1.18. LVO -304.

**INPUTS**

- `device` - the device, as `AddRtgDevice` answered it. Null does
  nothing, and so does one of the machine's own: a panel part and a
  function on PCI never go.

**RESULT**

Nothing.

**BEHAVIOR**

Every board its driver made of it is marked as gone first
(`RTGBF_GONE`, `RTGBF_NO_DISPLAY`): taken off the display, passed over
by `NextBoard` from now on, and answering `RTGERR_NO_DISPLAY` to a
show - but still a handle, with its buffers, for whoever holds it.
Then the driver's `detach` is called, where it has one, to stop the
hardware, and the device leaves the list and is freed. The boards are
the driver's to delete (`DeleteBoard`) when it is removed itself.

**CONTEXT**

- Waits: yes, while another task holds the device list or a board's
  lock, and if the driver does.
- Interrupts: no.
- Locks: takes the device list's lock, and inside it each board's. No
  spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The device is gone, and its tags are the caller's again. Its boards
stay the library's. The driver is one device less.

**BUGS**

None known.

**SEE ALSO**

`AddRtgDevice`, `DeleteBoard`, `NextBoard`

**EXAMPLES**

```zig
rb.RemRtgDevice(device);
```

## RemRtgDriver

Takes a driver off the library's list and frees it.

**SYNOPSIS**

```zig
fn RemRtgDriver(rb: *RtgBase, driver: *rtg.RtgDriver) bool
```

**SINCE**

1.0. LVO -268.

**INPUTS**

- `driver` - the driver's node, as `AddRtgDriver` answered it.

**RESULT**

True if it came off. False while it has a device, or a board or a bus
it made is still alive, and for a node that is not on the list.

**BEHAVIOR**

A driver whose boards are still alive keeps its code in use, so it is
not taken off under them: its boards are deleted (`DeleteBoard`) and
its devices taken away (`RemRtgDevice`) first, which only a test's
driver sees done. Whether the node is on the list is asked
first, by its address alone: one that is not is not read. The node and
the driver's state behind it are freed.

**CONTEXT**

- Waits: yes, while another task holds the driver list.
- Interrupts: no. It may wait.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

The node and the state are gone; the description is its module's, as
it was.

**BUGS**

None known.

**SEE ALSO**

`AddRtgDriver`, `DeleteBoard`, `RemRtgDevice`, `CloseTransport`

**EXAMPLES**

```zig
if (rb.RemRtgDriver(driver)) unload();
```

## RtgDelay

Waits `micros` microseconds.

**SYNOPSIS**

```zig
fn RtgDelay(rb: *RtgBase, micros: u32) void
```

**SINCE**

1.40. LVO -348.

**INPUTS**

- `micros` - how long, in microseconds; 0 comes back at once.

**RESULT**

None.

**BEHAVIOR**

The task waits on timer.device's microsecond unit, and other tasks
have the CPU meanwhile. Where the library could not open timer.device,
and where no signal is free for the wait, the time is spun away by the
clock instead (`SpinUs`): the call never comes back early.

**CONTEXT**

- Waits: yes.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

A signal is taken for the wait and given back. Nothing is allocated:
the request and its reply port are on the caller's stack.

**NOTES**

What a driver waits for while it brings up its hardware: a reset held,
a part settling, a link coming up. A wait for a frame is `WaitVBlank`.

**BUGS**

None known.

**SEE ALSO**

`RunPanelSequence`, `WaitVBlank`

**EXAMPLES**

```zig
rb.RtgDelay(10 * 1000); // the reset held for 10 ms
```

## RunPanelSequence

Sends a panel's bring-up, step by step, each with its wait.

**SYNOPSIS**

```zig
fn RunPanelSequence(rb: *RtgBase, sequence: [*]const u8, length: u32, send: *utility.Hook) i32
```

**SINCE**

1.40. LVO -344.

**INPUTS**

- `sequence` - the steps, as `RTGA_InitSequence` points at them: the
  command, the number of its parameters, the milliseconds to wait
  after it, then the parameters.
- `length` - their bytes, `RTGA_InitLength`; 0 sends nothing.
- `send` - the driver's hook, called for each step with null as its
  object and an `RtgPanelStep` as its message. It answers
  `RTGERR_OK` once the step has gone, or the error that stopped it.

**RESULT**

`RTGERR_OK`, every step sent and waited for. `RTGERR_BAD_TAGS` for
bytes that are not whole steps - a step's parameters running past the
end, a step cut short - and nothing is sent. Otherwise the first
answer of `send` that is not `RTGERR_OK`.

**BEHAVIOR**

The whole sequence is looked at before its first step is sent, so a
panel is never left half brought up by a sequence that is written
wrong. Then each step is handed to `send` in order, and after each
that has a wait the task waits that many milliseconds (`RtgDelay`).
A step `send` refuses ends the walk: the steps after it are not sent,
and its wait is not waited.

**CONTEXT**

- Waits: yes, for each step's wait, and as long as `send` does.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The bytes are the caller's and only read. The step `send` is handed
lives on this call's stack for the hook's call alone.

**NOTES**

A panel whose bring-up begins with a reset gets that from its driver
first: the reset line, or the command where there is none, and the
part's settling time (`RTGA_ResetMillis`, `RTGA_SettleMillis`).

**BUGS**

None known.

**SEE ALSO**

`RtgDelay`, `TxParam`

**EXAMPLES**

```zig
fn sendStep(hook: *utility.Hook, _: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const panel: *Panel = @ptrCast(@alignCast(hook.data.?));
    const step: *const rtg.RtgPanelStep = @ptrCast(@alignCast(message.?));
    const code = panel.rtg_base.TxParam(panel.io, @intCast(step.command), step.params, step.count);
    return @bitCast(@as(isize, code));
}

var hook: utility.Hook = .{ .entry = &sendStep, .data = panel };
const code = rb.RunPanelSequence(bring_up.ptr, @intCast(bring_up.len), &hook);
```

## RxParam

Sends a command and reads bytes back from the part on a bus.

**SYNOPSIS**

```zig
fn RxParam(_: *RtgBase, io: *rtg.RtgTransport, cmd: i32, buffer: ?*anyopaque, size: u32) i32
```

**SINCE**

1.0. LVO -284.

**INPUTS**

- `io` - the transport.
- `cmd` - the command.
- `buffer` - where the answer goes.
- `size` - how many bytes to read.

**RESULT**

`RTGERR_OK`, `RTGERR_NOT_SUPPORTED`, or what the driver answered.

**BEHAVIOR**

Nothing else reaches the bus between the command and the answer.

**CONTEXT**

- Waits: only if the driver does.
- Interrupts: no. The driver may wait on its bus.
- Locks: no spinlock may be held: a driver may wait.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The buffer is the caller's.

**BUGS**

None known.

**SEE ALSO**

`TxParam`

**EXAMPLES**

```zig
var id: [3]u8 = undefined;
_ = rb.RxParam(io, 0x04, &id, id.len);
```

## SetMonitorControl

Sets one of a monitor's own controls over its DDC.

**SYNOPSIS**

```zig
fn SetMonitorControl(rb: *RtgBase, code: u32, value: u32, transfer: *utility.Hook) i32
```

**SINCE**

1.44. LVO -356.

**INPUTS**

- `code` - the control, by MCCS's code: `RTGVCP_BRIGHTNESS`,
  `RTGVCP_CONTRAST` or another below 256.
- `value` - what it is set to, at most the largest
  `GetMonitorControl` answers for it.
- `transfer` - the driver's hook, called with null as its object and
  an `RtgDdcTransfer` as its message, the setting written. It answers
  `RTGERR_OK` once the bytes went, `RTGERR_IO` where the monitor did
  not answer.

**RESULT**

`RTGERR_OK` once the monitor took the message; `RTGERR_BAD_ARG` for a
code past 255 or a value past 65535, and nothing is sent; otherwise
what the hook answered.

**BEHAVIOR**

The setting is seven bytes written to the monitor at 0x37: the host's
address, the length, the opcode, the control, the value high byte
first, and the checksum. The monitor does not answer it; the 50 ms
it wants before it is spoken to again are waited out (`RtgDelay`),
whatever the hook answered, so the next question finds it ready.

**CONTEXT**

- Waits: yes, the 50 ms, and as long as the hook does.
- Interrupts: no.
- Locks: no spinlock may be held; the driver keeps other talk on the
  bus away, its own lock held around the call.
- Process: a Task will do.

**OWNERSHIP**

The transfer lives on this call's stack, for the hook's call alone.

**NOTES**

A value past the control's largest is the monitor's to take or leave;
a driver works out its values from the largest it was answered.

**BUGS**

None known.

**SEE ALSO**

`GetMonitorControl`, `RtgDelay`

**EXAMPLES**

```zig
var value: u32 = 0;
var most: u32 = 0;
if (rb.GetMonitorControl(rtg.modes.RTGVCP_BRIGHTNESS, &hook, &value, &most) == rtg.errors.RTGERR_OK) {
    _ = rb.SetMonitorControl(rtg.modes.RTGVCP_BRIGHTNESS, (percent * most + 50) / 100, &hook);
}
```

## TxColor

Sends a command and a run of pixels to the part on a bus.

**SYNOPSIS**

```zig
fn TxColor(_: *RtgBase, io: *rtg.RtgTransport, cmd: i32, color: ?*const anyopaque, size: u32) i32
```

**SINCE**

1.0. LVO -280.

**INPUTS**

- `io` - the transport.
- `cmd` - the command.
- `color` - the pixel bytes.
- `size` - how many.

**RESULT**

`RTGERR_OK`, `RTGERR_NOT_SUPPORTED`, or what the driver answered -
`RTGERR_UNDERRUN` among them: every byte went out, but some of them
were not the ones given.

**BEHAVIOR**

It comes back when the bytes have gone: the bus has been waited for.

**CONTEXT**

- Waits: yes, for the bus.
- Interrupts: no. The driver may wait on its bus.
- Locks: no spinlock may be held: a driver may wait.
- Process: a Task will do.

**OWNERSHIP**

The bytes stay the caller's, and are no longer read when this returns.

**BUGS**

None known.

**SEE ALSO**

`TxParam`, `RxParam`

**EXAMPLES**

```zig
_ = rb.TxColor(io, 0x2C, row.ptr, row.len);
```

## TxParam

Sends a command and its parameters to the part on a bus.

**SYNOPSIS**

```zig
fn TxParam(_: *RtgBase, io: *rtg.RtgTransport, cmd: i32, param: ?*const anyopaque, size: u32) i32
```

**SINCE**

1.0. LVO -276.

**INPUTS**

- `io` - the transport.
- `cmd` - the command; below zero sends the parameters alone.
- `param` - the parameter bytes, or null.
- `size` - how many.

**RESULT**

`RTGERR_OK`, `RTGERR_NOT_SUPPORTED` for a transport that cannot send,
or what the driver answered: `RTGERR_IO`, `RTGERR_TIMEOUT`.

**BEHAVIOR**

The driver's own send, handed straight through.

**CONTEXT**

- Waits: only if the driver does.
- Interrupts: no. The driver may wait on its bus.
- Locks: no spinlock may be held: a driver may wait.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The bytes stay the caller's.

**BUGS**

None known.

**SEE ALSO**

`TxColor`, `RxParam`

**EXAMPLES**

```zig
_ = rb.TxParam(io, 0x29, null, 0);
```
