# Displays: rtg.library

What a display is to this system, in three parts. The first is what a
program does with a board: finds it, puts it in a mode, shows buffers on
it, asks it about itself. The second is how a driver is written: what
it tells the library, and the little the library leaves it to do. The
third is the displays of the machines this system runs on, each with
what its driver makes of it. The calls themselves are in the reference:
[rtg](../autodocs/rtg.md) for a program's, and
[rtgdriver](../autodocs/rtgdriver.md) for a driver's.

**A program and its boards**

- [Where rtg.library sits](#where-rtglibrary-sits)
- [Boards, and the machine's display](#boards-and-the-machines-display)
- [Modes](#modes)
- [The monitor](#the-monitor)
- [Buffers](#buffers)
- [Handing on what was drawn](#handing-on-what-was-drawn)
- [Showing a buffer](#showing-a-buffer)
- [Several buffers at once: bands](#several-buffers-at-once-bands)
- [Blank, asleep, and the backlight](#blank-asleep-and-the-backlight)
- [The engine](#the-engine)
- [Mirroring the picture](#mirroring-the-picture)
- [The pointer and the overlay](#the-pointer-and-the-overlay)
- [Video layers](#video-layers)
- [Reading the display back](#reading-the-display-back)
- [Asking a board about itself](#asking-a-board-about-itself)
- [Settings: `display.prefs`](#settings-displayprefs)
- [Errors](#errors)

**Writing a driver**

- [What a driver is](#what-a-driver-is)
- [What it takes, and when it is asked](#what-it-takes-and-when-it-is-asked)
- [In the ROM or on the disk](#in-the-rom-or-on-the-disk)
- [What a driver keeps](#what-a-driver-keeps)
- [`attach`: making the boards](#attach-making-the-boards)
- [Display memory](#display-memory)
- [A panel's timings](#a-panels-timings)
- [A board with a connector](#a-board-with-a-connector)
- [How the picture reaches the glass](#how-the-picture-reaches-the-glass)
- [`show`](#show)
- [Frames](#frames)
- [The board's slots](#the-boards-slots)
- [A bus: transports](#a-bus-transports)
- [A device nothing can find](#a-device-nothing-can-find)

**The displays of these machines**

- [The boards](#the-boards)
- [The ESP32-S3's panels](#the-esp32-s3s-panels)
- [The ESP32-P4's DSI host](#the-esp32-p4s-dsi-host)
- [The 64-bit machines](#the-64-bit-machines)
- [Tools](#tools)

# A program and its boards

## Where rtg.library sits

```
  intuition.library    screens, windows, gadgets, the pointer
        |
  layers.library       which part of a screen each window owns
        |
  graphics.library     RastPorts: lines, text, fills, pictures
        |
  rtg.library          boards, modes, buffers, showing them
        |
  a driver             "rgb", "dcs" on "qspi", "dsi", "fw", "virtio", ...
```

rtg.library knows displays and nothing about drawing. A buffer is memory
with a width, a height, a pitch and a pixel format; whoever has it writes
into it and then says which rows changed. Everything that draws -
graphics.library's RastPorts, and through them layers and intuition -
draws into rtg buffers, and nothing above rtg.library knows what kind of
display is behind them.

**A program almost never opens it.** A window comes from intuition, its
drawing from graphics.library, and the display is intuition's: it decides
which screen is shown. rtg.library is for what sits under that - a
driver, a tool that reports on the displays (`C:Rtg`), a program that
wants a board's brightness or its counters, one that shows buffers of
its own - and it is worth knowing for anyone who wants to understand why
the picture behaves as it does.

```zig
const rtg = sdk.rtg;
const RtgBase = sdk.interface.rtg.RtgBase;

const lib = sys.OpenLibrary(rtg.RTGNAME, rtg.RTG_VERSION) orelse return dos.RETURN_FAIL;
defer sys.CloseLibrary(lib);
const rb: *RtgBase = @ptrCast(lib);
```

**The library has two interfaces.** `RtgBase` (`sdk/interface/rtg.zig`)
holds what a program calls. What only a driver calls - a description put
on the list, a bus's transfers, a frame said, a tag read - is
`RtgDriverBase` (`sdk/interface/rtgdriver.zig`): the same base, seen as
the other type. Both are slots of the one jump table, the drivers' after
the programs'. A driver opens nothing: the node the library makes for it
carries the base (`driver.rtg_base`).

`sdk/libs/rtg/` holds the types and numbers both sides share, and no
code: everything that is done is a call of the library's.

## Boards, and the machine's display

Three kinds of thing the library keeps:

- A **driver** is a module that knows one kind of display hardware,
  under a name ("rgb", "dcs", "dsi", "qemu", "fw", "virtio", "amd").
  Nothing of it runs until a device is offered to it.
- A **device** is hardware a driver can drive: a panel part of the
  board's list, named `panel.` and its number among the panels
  ("panel.0"), or a function on PCI whose class is a display, named by
  its place ("pci.01:00.0"). The picture a firmware lit is a device
  like the others, and says so.
- A **board** is one output of a device - a panel, or a connector -
  which the device's driver brought up. It is named after its driver and
  a number, in the order the driver's boards were made ("rgb.0",
  "fw.1"), and its handle is good for as long as the machine runs.

A program works with boards. Drivers and devices are what a tool
reports on, and what a driver writer reads about below.

**The first board is the machine's display**, and that is how everything
finds it:

```zig
const board = rb.NextBoard(null) orelse return dos.RETURN_FAIL;
```

`NextBoard` walks the boards in the order of their priority: as their
drivers made them, a board that took over the display the machine
started with (`RTGBF_ADOPTED`) ahead of the rest, the firmware's picture
last, and the board the settings name first (`FIRST=YES`, below) in
front of all. So a machine with a display of its own and the firmware's
shows on its own, and one whose driver makes a board of each output
comes up on the monitor it started on. A board
whose device has gone - a display that was unplugged, a firmware's
picture a driver took over - says `RTGBF_GONE`: the walk passes over
it, a show on it answers `RTGERR_NO_DISPLAY`, and whoever holds its
handle or a buffer of it holds something valid still. `FindBoard` finds
a board by its name, gone or not.

**The machine's display is lit at boot.** graphics.library's init has
the devices offered to the drivers (`BindRtgDrivers`), takes the first
board, puts it in its mode of the screen's size (`SYSTAG_ScreenWidth`
and `SYSTAG_ScreenHeight`), or in its default mode where it has none
such, and shows a first buffer, black. The mode is what says which way
up a panel that can be turned runs: the 3.5" board's default is
upright, 320 by 480, and its screen 480 by 320. A machine whose ROM has
no driver for its display comes up dark and has its picture once
`C:BindDrivers` has loaded one from the disk: graphics.library gives a
board that is in no mode its first picture the first time the display
is asked for.

**Told of it.** `AddRtgNotify(task, signals)` has a task signalled
whenever something about the boards changed: a board made or gone, a
monitor come or gone, a list of modes made again, a mode set, another
board made the first. The signal says only that something changed; the
task walks the boards and reads each one's `changes` (`GetBoardInfo`),
which is raised with every such change of that board. `RemRtgNotify`
gives the notification back.

```zig
const bit = sys.AllocSignal(-1);
const notify = rb.AddRtgNotify(sys.FindTask(null).?, @as(u32, 1) << @intCast(bit));
defer rb.RemRtgNotify(notify);
```

**When the first board is another.** A driver loaded from the disk, or
a settings line, makes another board the first while screens are open.
intuition.library is told (it asks with `AddRtgNotify`), and gives the
screens of the board that was the first to the new one - the desktop
goes with the machine's display -, and so the screens of a board that
is gone: the old board shows nothing, each of the screen's buffers goes
over with `RehomeBitMap`, and the first board shows its screens in the
mode nearest their size, the pointer with them. Every other display
keeps its screens, through a mode set on its board and while its
monitor is away. The buffers' handles stay, so nothing is opened
or drawn again. audio.device asks to be told too, and plays through the
new display's link where that is the output it would have chosen at the
start. A program that shows buffers of its own does the same:

```zig
const first = rb.NextBoard(null).?;
_ = rb.ShowBitMap(old, null);
if (rb.RehomeBitMap(picture, first) == rtg.errors.RTGERR_OK) _ = rb.ShowBitMap(first, picture);
```

`RehomeBitMap` leaves the memory where it is when the new board reads
buffers from there too - both take them from the system's memory, as
the 64-bit machines' drivers all do - and copies the pixels into the
new board's memory where it does not; then `pixels` and `pitch` of the
handle are other than they were, and nothing may draw into the buffer
during the call.

**The lists.** `GetRtgDrivers` and `GetRtgDevices` copy the drivers and
the devices out, for a program that reports on them: each driver with
its version, what it makes and how many devices, boards and buses it
has; each device with its name, what it is, the driver that took it,
the boards made of it, and in its flags whether the firmware lit it
(`RTGDVF_FIRMWARE`) and whether the settings switched its drivers from
the disk off (`RTGDVF_DRIVER_OFF`).

```zig
var found: [8]rtg.RtgDeviceInfo = undefined;
const there = rb.GetRtgDevices(&found, found.len);
for (found[0..@min(there, found.len)]) |*device| list(device);
```

## Modes

A board has modes: each a width, a height, a pixel format, the bytes a
row, the pixel clock and the refresh, with a name ("1024x600", and
"1024x600@75" where the board has that size at more than one refresh)
and a number. The number is the board's own, from 1, and stays the
mode's for as long as the board lives; a mode is named by it, and a
program holds no pointer into the board's list.

`GetBoardModes` copies the list out, the larger picture first; each
copy says in its flags whether it is the board's default
(`RTGMF_DEFAULT`), the mode the board is in (`RTGMF_CURRENT`), a
picture a quarter turn round (`RTGMF_TURNED`) or interlaced
(`RTGMF_INTERLACED`). `FindBoardMode` answers the number of the mode of
exactly that size, refresh and format - `RTG_ANY` leaves a figure open,
so all four `RTG_ANY` is the board's default, which the settings may
name ([Settings](#settings-displayprefs)) - or 0. `BestBoardMode`
answers the mode nearest a wish and copies out what it is: of the size
wished for where the board has it, else the smallest that holds it,
else its largest. On a display of one mode that is always that mode, and
the caller sees what it got by comparing the copy with what it asked
for. `ShowBoard` puts the board in the mode of a number and shows a
picture in it, as one step ([Showing a buffer](#showing-a-buffer)).

```zig
var got: rtg.RtgMode = .{};
const mode_id = rb.BestBoardMode(board, 800, 600, rtg.RTG_ANY, rtg.RTG_ANY, &got);
if (got.width != 800 or got.height != 600) tellOf(&got);
const picture = rb.AllocBitMap(board, got.width, got.height, got.format, rtg.bitmaps.RTGBMF_DISPLAYABLE) orelse return;
const whole = [_]rtg.RtgBand{.{ .bitmap = picture }};
_ = rb.ShowBoard(board, mode_id, &whole, whole.len);
```

A board is in no mode until it is first shown something: it is made
dark, and its driver lights it with the first picture. A buffer is the
board's and not a mode's. It is made at any size, before the board is in
a mode or while it is in another, and lives through every mode change
with its memory; a mode shows the buffers of its own size, row length
and format, and refuses the others with `RTGERR_NOT_DISPLAYABLE` or
`RTGERR_BAD_FORMAT` - except on a board that scales its bands (below).

A panel has the modes its driver makes of its part - one, or two where
it can run upright and on its side. A firmware's framebuffer has the one
mode it was lit in. A board with a connector - an HDMI port, an
emulator's window - has the modes the monitor on it names that the
board can make; `Rtg <board> MODES` lists them.

## The monitor

A board's monitor is what is on its connector. A panel is a monitor
that is always there; a board with a connector (`RTGBF_CONNECTOR`) has
one that comes and goes. `GetBoardMonitor` copies out what the library
last saw there: whether a monitor is on it (`RTGMON_PRESENT`), and where
its description was read (`RTGMON_EDID`) the maker's letters, the
product and serial numbers, its name, the picture's size in
millimetres, when it was made, and what it takes - HDMI's packets
(`RTGMON_HDMI`), sound (`RTGMON_AUDIO`), a choice of its RGB range,
scrambling, its fastest clock. The sound is described as its audio and
speaker allocation blocks name it: the most channels of uncompressed
sound (`audio_channels`), the rates and sample sizes at that many
(`audio_rates`, `RTGAUDIO_RATE_*`; `audio_sizes`, `RTGAUDIO_BITS_*`),
the rates two channels take (`audio_stereo_rates`) and the speakers
(`speakers`, `RTGSPEAKER_*`); a monitor that plays sound and names none
of it plays two channels at 32, 44.1 and 48 kHz in 16 bits to the front
pair. `ReadBoardEDID` copies out the EDID's bytes.

```zig
var monitor: rtg.RtgMonitorInfo = .{};
_ = rb.GetBoardMonitor(board, &monitor, @sizeOf(rtg.RtgMonitorInfo));
if (monitor.flags & rtg.modes.RTGMON_PRESENT == 0) return; // nothing on the connector
```

The board's modes are made of what its monitor names. The library reads
the EDID as the board is made and again whenever the board's driver
says its monitor changed, and lists every timing the monitor names that
the board can make, up to the fastest clock the monitor takes: its
detailed timings as they are, and a size, a bit or a number with the
standard's timing. The mode the monitor prefers is the default; where
the board cannot make that one, 1920 x 1080 at 60 Hz where the monitor
names it, else the largest. A mode's number stays: the list made again
for a monitor gives a mode of the same figures the number it had. A
connector with nothing on it, or a monitor that says nothing the board
can make, leaves the board with a mode of its own - the size its part
names at 60 Hz, or what its driver added - so the output is there for
the monitor that comes; the board says `RTGBF_NO_DISPLAY` meanwhile, and
is shown on all the same.

When the monitor of a board in a mode is changed for another, or
pulled, the board stays in its mode where the new monitor has it - the
link is brought up again for it, and what was shown stays shown. Where
the new monitor has not got the mode, what was shown is shown in the
mode that monitor prefers - with none on the connector, the board's own
- scaled by the ratio of the two widths
([bands](#several-buffers-at-once-bands)), so a monitor that is there
is not left dark; whoever showed it is told and may show again in a
mode of its choice. A board that scales no bands, or whose driver
refuses that mode - or cannot bring the link up again for the mode it
is in - stays in the mode it is in, showing what it showed, until a
monitor that has the mode comes or it is put in another: what it shows
is not lost to a monitor. A board in a mode that shows nothing is
moved the same way, so its output - and the sound of a link that
carries it - is there for the monitor that comes.

## Buffers

```zig
// info from GetBoardInfo (below): the display's size and format.
const picture = rb.AllocBitMap(board, info.width, info.height, @intFromEnum(info.format), rtg.bitmaps.RTGBMF_DISPLAYABLE) orelse {
    _ = dl.PutStr("No buffer\n");
    return dos.RETURN_FAIL;
};
defer rb.FreeBitMap(picture);
```

An `RtgBitMap` comes out of the board's **display memory**: a stretch
of memory the board reads, which the library hands buffers out of, or -
on most boards - the system's own memory, a buffer taken when it is
allocated and given back when it is freed, up to as much as the board
allows at once ([Display memory](#display-memory)). Either way a
program asks the board for a buffer and frees it, and `GetBoardInfo`
says how much there is.

`RTGBMF_DISPLAYABLE` asks for a buffer the board can show: memory it can
read, laid out as its mode wants it. Rows start on the board's
alignment, a cache line unless the driver says otherwise, because a
display reads its memory a line at a time. A buffer from memory the CPU
reaches through a cache the display does not see is `RTGBMF_CACHED`.

`AttachBitMap` makes a buffer over memory the caller already has: the
pixels, width, height, pitch and format are read out of the description,
and only the handle is allocated. `FreeBitMap` then gives back only the
handle.

`SwapBitMapMemory(bitmap, other)` gives two buffers of one board and one
format each other's memory and its shape - pixels, size, pitch, where it
lies in display memory and the flags that say what memory it is - in one
step, while the handles keep the rest: so whoever holds a handle holds
the other memory from then on, and freeing a handle gives back what it
holds then. It is how a buffer gets new memory of another size without
a new handle: layers.library makes a buffer of a window's new size,
copies the picture into it, exchanges the two and frees the one holding
the old memory. The pixels are not copied by the call, a buffer the
board shows is refused (`RTGERR_IN_USE`), and nothing may draw into
either meanwhile.

**The head of a buffer is a drawing surface.** An `RtgBitMap`'s first
seven fields - `pixels`, `width`, `height`, `pitch`, `size_bytes`,
`format`, `flags` - are a `Surface`, in that order, and a check at compile
time keeps them so. graphics.library draws on a `Surface`, so it is
handed an rtg buffer by pointer and nothing is translated. The fields past
the head are the library's and the board's.

The pixel formats are `PixelFormat`: `rgb565` on the ESP32s' panels,
`bgra32` on the displays of the 64-bit machines, and `rgba32`, `rgb24`,
`bgr24`, `argb1555`, `indexed8`, `gray8` and `mono1` for buffers that
are not shown. A pixel's bytes lie in memory in the order its format's
name gives its channels; graphics.library turns a colour into a pixel of
a format, and draws with it. `RtgFormatBits(format)` says how many bits
a pixel of a format takes and `RtgRowBytes(format, width)` how many
bytes a row of them needs, 0 for a format the library does not know;
each is a call, so it is read once and not in the loop over the pixels.

## Handing on what was drawn

Writing into a buffer is not yet showing it. A board does one of three
things with its picture:

- **It streams** (`RTGBF_STREAMING`): the board reads its memory over and
  over by itself. What the CPU writes reaches the board's eyes once it is
  out of the cache.
- **It has a picture of its own**, which it is sent: a controller's
  memory behind a bus, an emulator's copy. Nothing reaches the glass
  until it is delivered.
- **It reads the picture out of RAM** every frame by itself, wherever it
  is told the picture is. There is no stream to keep fed and nothing to
  send, so showing a buffer is naming its address, and what the CPU
  writes is on the glass by the next frame once it is out of the caches,
  where the display does not see them.

Whichever it is, the writer says what it wrote, with
`RefreshRect(bitmap, &rect)` - a window on a wide display, a picture
drawn a tile at a time - or with a null rectangle for the whole buffer.
A board whose display reads the buffer itself writes the rectangle back
out of the cache, whichever buffer it is in. A board whose display has a
picture of its own is delivered the rectangle as the display's: the
lines of each band that shows the buffer, with the overlay and the
pointer over them; what is written into a buffer no band shows goes
nowhere and costs nothing. On a board that reads its buffers itself,
rectangles that do not overlap may be handed on by several tasks at
once.

**graphics.library does this for its RastPorts.** Every drawing call hands
on the rows it touched. Between `BeginDraw` and `EndDraw` the rows are
gathered instead, in the buffer's `dirty_top` and `dirty_end`, and the last
`EndDraw` hands the lot on at once - one send for a whole window redrawn,
and never a half-drawn row on the glass. A program that writes pixels
itself, past graphics.library, calls `RefreshRect` when it has finished.

## Showing a buffer

```zig
if (rb.ShowBitMap(board, picture) != rtg.errors.RTGERR_OK) return dos.RETURN_FAIL;
```

`ShowBitMap` makes a buffer the one the display shows. On a streaming
board that is a flip: the new buffer is taken up at the start of a frame,
whole, and the call returns when it has - from then on the old one is not
read and may be drawn into. Nothing is copied and nothing tears. A board
with a picture of its own is sent the whole new buffer; a display that
reads RAM is told the new buffer's address.

What changes a board is done one task at a time. `AllocBitMap`,
`AttachBitMap`, `FreeBitMap`, `ShowBitMap`, `ShowBoard`,
`RehomeBitMap` and `SwapBitMapMemory` hold the board's lock while they
work, the driver's show inside it: a buffer is never freed between a show and its mark, and two
shows of one board follow each other. So each of them may wait for as
long as a show takes - a frame on a streaming board - and none is called
with a spinlock held. Handing on what was drawn (`RefreshRect`) and the
engine's calls never take the board's lock: many tasks call them, at
every draw. On a board whose display has a picture of its own, handing
on takes the board's compose lock for the delivery, as a pointer move
does.

So **double buffering** is two buffers and two calls: draw into the one
not shown, show it, draw into the other. intuition does exactly this for a
screen with `AllocScreenBuffer` and `ChangeScreenBuffer`.

A buffer being shown is marked `RTGBMF_SHOWING`, and `FreeBitMap` refuses
it: the display is still reading it. `BoardDisplayBitMap` answers which
buffer that is. `ShowBitMap(board, null)` shows nothing: the board stays
in its mode, dark.

`ShowBitMap` shows in the mode the board is in, and puts a board in no
mode into its default. `ShowBoard(board, mode_id, bands, count)` names
the mode as well - 0 keeps the one the board is in - and what is shown
in it, in bands (below); one band from the top is one whole buffer, and
no band nothing. The mode and the picture are one step: the driver is
handed both at once, and the board is in the new mode with the new
picture or, where the driver refuses, in the old mode with what it
showed. Where the driver cannot show that again either, the board is in
no mode and shows nothing, `GetBoardInfo` says so (`mode_id` 0,
`changes` counted), and the next show puts it in a mode again.

A show that fails changes nothing: the call answers the error, the
display goes on reading the buffer it read, that one stays marked, and
the one refused may be freed. On a board that is sent its picture, rows
of the buffer refused may have gone over the bus before the send failed;
`RefreshRect` of the buffer still shown sends it again. The ESP32-P4's
`dsi` boards do not keep this yet (`ShowBoard`, BUGS): they keep the
buffers of a show they refused and read them when the pointer next
moves or is first laid, so a program keeps them until a later show has
answered `RTGERR_OK`.

**Waiting for a frame.** `WaitVBlank(board, frames)` waits for frames
of the display to end: 0 is the next one. It comes back on every board.
A board whose driver says when each frame ends is waited for by its
frames, no longer than two frames' time for each frame asked for: past
that the answer is `RTGERR_TIMEOUT`, so the call comes back on a board
whose stream stands still, and the board is waited for by the clock
until its frames come again. A board that says none - a controller
behind a bus, an emulator's display, a firmware's framebuffer, any board
before its stream has begun or while it is asleep - is waited for by the
clock, a frame's time for each frame asked for at the board's refresh
rate, 60 a second where it names none; the answer is `RTGERR_OK`, and a
program that paces itself by the display runs at the speed it would on
one that says its frames. `GetBoardInfo` says which it is just now
(`RTGBC_VBLANK`), and `GetBoardStats` counts the frames said (`blanks`):
a program that reads the count before and after its work sees whether a
frame began meanwhile.

## Several buffers at once: bands

```zig
const bands = [_]rtg.RtgBand{
    .{ .bitmap = behind, .line = 0, .origin = 0 },
    .{ .bitmap = front, .line = 120, .origin = 120 },
};
_ = rb.ShowBoard(board, 0, &bands, bands.len);
```

`ShowBoard` shows up to `RTG_MAX_BANDS` buffers at once, each in a
band of display lines. A band runs from its `line` down to the next band's
line, or the display's bottom, and shows its buffer's rows with the
buffer's first row at display line `origin`: line `y` shows row
`y - origin`. The first band starts at line 0, every other below the one
before.

This is what a screen pulled down by its bar is. The front screen's buffer
is a band from the line its top edge is at, with its origin there; the
screen behind is a band above it, from its own top; and so on up. Moving a
screen changes the bands and nothing else: no buffer is drawn again or
copied.

A band with `RTGBANDF_REPEAT` in its `flags` shows its buffer's first row
on every line. One row then fills a stretch of any height, which is how
intuition shows the empty part of the display above the backmost screen:
a row of that screen's background pen, repeated.

**A buffer of another size.** On a board with `RTGBC_SCALE_BANDS` in
its `caps` a band's buffer need not be the mode's size. One of another
width is shown scaled by the ratio of the mode's width to its own, both
ways the same: it fills the display's width, and line `y` of its band
shows its row `(y - origin) * buffer width / mode width`. A buffer half
as wide as the mode shows each pixel twice across and on two lines;
where the mode's width is no whole number of the buffer's, each pixel is
mixed of the four around its place. A line whose row the buffer has not
got is black, so a picture of another shape leaves a black stretch
below it. Every board whose picture the library composes has the cap,
and a display whose planes scale (`RTGBF_SCALES`) reads such a buffer
itself. What is written into the buffer is handed on with `RefreshRect`
as into any other. `C:test/Bands` shows three buffers so - one of the
mode's size, one at twice its size and one at two thirds - and draws
into the second while it is shown.

The call checks the bands before the board sees them: in order, every
buffer the board's own and displayable, of the mode's format, and - on
a board that scales no bands - of the mode's width and row length and
as high as the mode except a repeating one. Every buffer in a band is
marked showing; `BoardDisplayBitMap` answers the last band's, the one
at the bottom. A streaming board takes the new bands up at a frame's
start, as a flip. The library keeps the bands a board shows, and hands
them to the driver again when the board's monitor changes for one that
takes the mode.

A board that shows one whole buffer and no more has `RTGBC_BANDS` clear
in its `caps`, and answers anything else than one buffer from the top
with `RTGERR_NOT_SUPPORTED`; one plain band at origin 0 is just
`ShowBitMap`. A board has bands where its display reads several buffers
itself, and wherever the library composes its picture: each line is
then fetched from the band that covers it. A board that composes into a
frame of its own answers `RTGERR_NO_MEMORY` where it has no memory for
that frame, and goes on showing what it showed. After bands a board
refuses, intuition shows the front screen alone.

## Blank, asleep, and the backlight

```zig
_ = rb.SetBoardPower(board, rtg.boards.RTGPWR_ASLEEP);
// ...
_ = rb.SetBoardPower(board, rtg.boards.RTGPWR_ON);
```

A board is in one of three power states, and `SetBoardPower` answers
the one it reached.

| State | What it is | Back in |
|---|---|---|
| `RTGPWR_ON` | the picture shown | - |
| `RTGPWR_BLANK` | the picture black, everything else running | a frame |
| `RTGPWR_ASLEEP` | the backlight off, a panel's display off, a monitor sent to sleep | about a second |

The library keeps the state (`GetBoardInfo`, `power`) and everything
the board showed through it. What is shown, drawn or moved while the
board is dark is kept, and is on the glass when it is on again, with the
backlight at the brightness it had; nobody remembers what to put back.
Blank is the library's on every board whose picture it composes: the
display is delivered black, and nothing more until the board is on
again. Asleep is the driver's (`RTGBC_POWER`); a board whose display
does not sleep by itself is blank instead, and the call answers
`RTGPWR_BLANK`. The Blanker puts the display to sleep so.

`SetBoardBrightness` sets the backlight, 0 to 100 whichever way round
the part counts, on a board that has one (`RTGBC_BRIGHTNESS`);
`GetBoardInfo` answers the value the library keeps (`brightness`) and
how many levels there are (`brightness_steps`): 2 for a line that is on
or off, 101 for a level for each per cent. A panel's backlight is lit
with the board's first picture, at what its part asks
(`RTGA_Brightness`), else in full. A brightness set while the board is
asleep is kept, and is what it wakes with.

A monitor on a connector keeps a brightness of its own. The first
picture leaves it: only `SetBoardBrightness`, or a brightness its part
asks, changes it, and a monitor is told at once even while its board is
asleep. `GetBoardInfo` asks the monitor what it is at, so `brightness`
follows the monitor's own buttons; that question takes some tenth of a
second, and where the monitor does not answer `brightness` is what was
last heard or set. `C:Backlight` reads and sets the brightness.

**The link's sound.** A link that carries sound beside the picture - an
HDMI port - has `RTGBC_AUDIO`. The sound's driver is another module,
which feeds the samples its own way; what the link has to send with
them is the display's driver's. `SetBoardAudio(board, &format)` has the
link carry that sound from now on - its sample rate, channels and bits
a sample (`RtgAudio`) - and `SetBoardAudio(board, null)` none.
`RTGERR_NO_MODE` says the link is not up, `RTGERR_NOT_SUPPORTED` that
it does not carry that format, or that the monitor is sent no packets.
The driver keeps the format and sets its side up again when the mode
changes while the sound plays. Whether the monitor plays sound, and
what of it, is in `GetBoardMonitor` (`RTGMON_AUDIO`, `audio_channels`).

## The engine

Some boards have an engine that does a few things to a buffer faster
than the CPU:

| Call | What it does | Cap |
|---|---|---|
| `FillRect` | a rectangle in one colour | `RTGBC_FILL_RECT` |
| `CopyRect` | a rectangle from one buffer to another, or within one | `RTGBC_COPY_RECT` |
| `CopyRects` | several rectangles from one buffer to another, as one job | `RTGBC_COPY_RECT` |
| `BlitTemplate` | a one-bit shape in two colours, or one over what is there | `RTGBC_BLIT_TEMPLATE` |
| `BlitPattern` | a one-bit tile, anchored to the buffer | `RTGBC_BLIT_PATTERN` |
| `BlendPixels` | pixels of the caller's own laid over by their coverage, times a constant alpha | `RTGBC_BLEND_PIXELS` |
| `BlendRect` | a colour laid over by its alpha | `RTGBC_BLEND_RECT` |
| `ScalePixels` | a part of a picture scaled to a rectangle's size: mixed between its pixels where it is made larger, averaged over all it covers where it is made smaller | `RTGBC_SCALE_PIXELS` |

`CopyRects` is the pieces of a window seen between others, copied on to
the display: an engine that shares its work between cores has the cores
woken once; a board without it is given them one by one, as `CopyRect`
gives them. Every job is done when its call returns.

**The library never does these in software.** A board without the
operation answers `RTGERR_NOT_SUPPORTED`, and the bit for it is clear in
`RtgBoardInfo.caps`; so does a board whose engine does not take a job -
a format, a size, memory it cannot reach. A caller that finds the bit
clear, or is answered so, does the work itself, which is what
graphics.library does. Every rectangle is cut down
to the buffer before the board sees it; a rectangle with nothing inside
is `RTGERR_OK` and no work. The colours are in the buffer's format, a
blend's as 0xAARRGGBB. What a shape or a picture is drawn from moves
with the cut, so a cut shape or picture is cut rather than slid; a
pattern is anchored to the buffer and is not moved; a scale's rectangle
is not cut at all - one not wholly inside the buffer is refused, since
a cut would move the picture under it. The source of `CopyRect` and the
pictures of the blends and the scale need not be a board's: memory of
the caller's own, described in an `RtgBitMap` or an `RtgPixels`, will
do where the engine can read it.

A copy into a buffer a flipped board shows is held apart from the
picture the board makes of its buffers, so a window's next frame copied
whole is on the glass whole (`CopyRect`, `CopyRects`). A writer of whole
rectangles that is not the engine has the same between `LockBitMap` and
`UnlockBitMap`: graphics.library takes them around the rectangles it
copies itself (`BltBitMapRects`). On a board that is not flipped the two
do nothing.

graphics.library hands the engine what it can: a plain fill, a blit
without a mask (`BltBitMapRastPort` and every window move, refresh and
backing store behind it), a shape or a tile in pens that cover fully,
neither complemented nor blended (`BltTemplate`, `BltPattern`),
`BlendPixelArray`, a translucent pen filled under `DRMD_BLEND`, and a
smooth scale (`RPTAG_Smooth`) whose destination is one whole piece of a
board's buffer. What the board refuses it does
itself, with the same result. For a buffer with no drawing state it has
three calls that go the same way, the engine's where it takes the job
and the cores' otherwise - `BltBitMapRects`, `BlendBitMapPixels` and
`BlendBitMapRect` - which is how layers.library copies a window's
pieces on to the display, lays a window seen through, and darkens what
a shadow falls on. Where no board has an engine - the ESP32-S3's, and
the 64-bit machines' but an AMD display's - graphics.library draws with
the CPU, and on the
64-bit machines on every core: a fill, a shape, a pattern, a move, a
picture laid over or scaled smooth that covers much of a buffer is cut
into bands of rows, which exec's workers draw at once (`ShareWork`); a
small job is drawn by the task that asks.

## Mirroring the picture

`MirrorBoard(board, mirror_x, mirror_y)` mirrors the picture left to
right, top to bottom, both, or shows it as it lies. Each axis has a cap
(`RTGBC_MIRROR_X`, `RTGBC_MIRROR_Y`), and an axis the board has not got
is refused with nothing changed. The picture, the overlay and the
pointer are mirrored alike on the way to the glass: whoever draws and
whoever moves the pointer works in the picture's own coordinates, and
nothing above the board changes. `GetBoardInfo` says how the picture is
turned (`mirror_x`, `mirror_y`), which is what touch.device reads so
that a finger lands on what it touches.

Who mirrors is the board's. Hardware that can does it itself - a
controller by its scan direction, a display in its planes, a stream by
sending its lines last first. Every other axis of a picture the library
composes is mirrored by the library as it composes: top to bottom is
the rows fetched the other way round, left to right each row turned
round. A picture the library mirrors is not read by the display itself
meanwhile.

A quarter turn is not this: it is a mode of the board's with its sides
exchanged, where a board has one (`RTGMF_TURNED`), chosen with
`ShowBoard`.

## The pointer and the overlay

On a board with `RTGBC_POINTER` a small image is laid over the picture
on its way to the glass, without the picture ever holding it - so the
pointer can move over a screen that is being drawn without either
disturbing the other. A board that has the means lays it itself: a
cursor plane, or a stream's own copy. On a board whose picture the
library composes, the library lays it as it composes, and a move is the
rectangle the image left and the one it came to, delivered again.

- `SetBoardPointer(board, image, hot_x, hot_y)` takes a surface with an
  alpha channel, at most `RTG_POINTER_MAX` (64) each way, and converts it
  once into the board's format with a one-bit mask. Pixel `(hot_x, hot_y)`
  is the point.
- `MoveBoardPointer(board, x, y)` puts the point at `(x, y)`, in the
  coordinates a caller draws in. It holds the board's compose lock while
  the pointer moves, and on a board reached over a bus waits for the
  send, so it is called from a task, never with a spinlock held;
  intuition calls it on every pointer event.
- `ShowBoardPointer(board, show)` lays it over the picture or stops.

intuition drives all three from the mouse; a program sets its window's
pointer with `SetWindowPointerA` and leaves the board to intuition.

On a board with `RTGBC_OVERLAY` a second image is laid the same way,
under the pointer: a dragged icon.

- `SetBoardOverlay(board, image, hot_x, hot_y)` takes a surface with an
  alpha channel of up to `RTG_OVERLAY_MAX` (160) each way and converts it
  once, its coverage dithered into the one-bit mask by a 4x4 ordered
  pattern, so a soft edge or a see-through picture keeps its look as
  dots. It follows the pointer, its point at the pointer's point, and is
  shown whether the pointer is or not. Null takes it away.
- `MoveBoardOverlay(board, x, y)` puts it somewhere of its own; it stays
  there until it is moved again or given a new image.

intuition's `BeginDrag` and `EndDrag` are how a program drags.

A 32-bit surface's bytes are its channels in the order its format names
them: `rgba32` is red, green, blue, alpha, a byte each.

## Video layers

A board with `RTGBC_VIDEO` has a plane of its controller that shows a
picture in YUV itself: a film's frame is handed to it as the decoder
made it, and the controller reads its planes as it scans the display
out, turning them into colours and scaling them into a place on the
display. Nothing is converted, scaled or composed by the processor.

```zig
// What the frames will be, so that a controller that cannot make the
// display's colours out of them says so now rather than showing them wrong.
const kind = [_]utility.TagItem{
    .{ .tag = rtg.RTGVA_Matrix, .data = frame.picture.matrix },
    .{ .tag = rtg.RTGVA_Transfer, .data = frame.picture.transfer },
    .{ .tag = rtg.RTGVA_Primaries, .data = frame.picture.primaries },
    .{ .tag = rtg.RTGVA_Range, .data = frame.picture.range },
    .{ .tag = rtg.RTGVA_Depth, .data = frame.picture.depth },
    .{},
};
const layer = rb.OpenVideoLayer(board, &kind) orelse return putThroughGraphics();
defer rb.CloseVideoLayer(layer);
_ = rb.MoveVideoLayer(layer, &.{ .x = 100, .y = 80, .width = 1280, .height = 720 });
const all = rtg.RtgRect{ .width = @intCast(frame.width), .height = @intCast(frame.height) };
if (rb.ShowVideoFrame(layer, &frame.picture, &all) != rtg.errors.RTGERR_OK) putThroughGraphics();
```

- `OpenVideoLayer(board, tags)` takes one of the board's layers, or
  answers null: without `RTGBC_VIDEO`, when they are all taken, or for
  pictures whose colours the plane cannot make. A screen's
  board is intuition's `SA_Board` (GetScreenAttrs). The layer is under
  the screens' picture unless `RTGVA_Under` is FALSE, and its fields say
  what it is: `RTGVLF_UNDER`, the `key` colour it is seen through, and
  how large a picture it takes and how far it scales one (`max_width`,
  `max_height`, `max_up`, `max_down`).
- The tags also say what the pictures will be - `RTGVA_Matrix`,
  `RTGVA_Transfer`, `RTGVA_Primaries`, `RTGVA_Range` and `RTGVA_Depth`,
  as `RtgYuv` says them, an ordinary film (BT.709, eight bits, video's
  range) unless given. A controller's converter holds one matrix and no
  curve, so a film of high dynamic range, one in BT.2020's red, green
  and blue, or one of ten bits gets no layer: it goes through graphics,
  which maps such a film into the screen's range. Better no layer than
  a film shown flat and grey. A stream and its container give these in
  ITU-T H.273's numbers; `RtgCicp(kind, value)` turns one of them into
  `RtgYuv`'s - `RTGCICP_MATRIX`, `RTGCICP_TRANSFER` or
  `RTGCICP_PRIMARIES` says which table it is of - and answers below zero
  where the number says nothing.
- `MoveVideoLayer(layer, place)` puts it in the display's coordinates -
  a window's place on its screen, the screen's `SA_Top` added. An empty
  place hides it.
- `ShowVideoFrame(layer, picture, src)` shows `src` of the picture,
  scaled into the place, from the next frame, and returns once the
  controller has taken it: the frame shown before may then be given
  back to the decoder. This one stays lent until the next is shown or
  the layer closes - to the controller, and to a capture of the display
  (below), which lays it where the layer is seen; the `RtgYuv` itself is
  copied. A picture the layer cannot take - its planes where
  the controller does not reach, a scale past its limits - shows
  nothing and answers `RTGERR_BAD_ARG`, and goes through graphics
  instead.
- `CloseVideoLayer(layer)` hides it and gives it back, once the last
  picture is no longer read; before the board is deleted.

**Under the picture** a layer is seen only where the picture has its
key colour: a program fills its film's place with `key`, and whatever
lies over the place - another window, a menu, the pointer - hides the
film as it hides anything. A layer over the picture covers whatever is
there; a board that cannot put its picture over a layer opens it over,
and says so.

The place follows a window only as fast as its program moves it:
dragged, the film trails the window by about a frame.

## Reading the display back

A capture reads the picture as the monitor shows it - or one buffer of
the board as it was drawn - and, from one read to the next, only what
changed. It is how a recorder, a screenshot or a remote desktop sees
the screen.

```zig
const capture = rb.OpenDisplayCapture(board, &[_]utility.TagItem{
    .{ .tag = rtg.RTGCA_Pointer, .data = 1 },
    .{},
}) orelse return error.NoCapture;
defer rb.CloseDisplayCapture(capture);
const frame = rtg.Surface{ .pixels = memory, .width = capture.width, .height = capture.height, .pitch = capture.width * 4, .format = .bgra32 };
var boxes: [rtg.RTG_CAPTURE_BOXES]rtg.RtgRect = undefined;
while (recording) {
    const changed = rb.ReadDisplayCapture(capture, &frame, &boxes, 0);
    if (changed > 0) encode(&frame, boxes[0..@intCast(changed)]);
    waitForTheNextFrame();
}
```

- `OpenDisplayCapture(board, tags)` reads the whole display, or the part
  `RTGCA_Box` names; `RTGCA_BitMap` reads one of the board's buffers
  instead - a window's own, covered or not, which layers.library answers
  for the window's layer (`WA_Layer`) where its windows are composed
  (`GetLayerAttrs`' `LATAG_GetBitMap`, layers 0.20). `RTGCA_Pointer` lays the
  pointer into the picture. Its fields say what it reads: `width` by
  `height` from (`left`, `top`) - for a buffer, its size as it is
  opened.
- `ReadDisplayCapture(capture, into, boxes, flags)` writes the
  rectangles that changed since the last read into the caller's picture
  and lists them, `RTG_CAPTURE_BOXES` at most - merged past that - and
  answers how many: all of it at the first read, none for a still
  screen. `into` is kept from read to read, in the picture's own format
  or, converted, in `bgra32`, `rgba32`, `bgr24`, `rgb24`, `rgb565`,
  `argb1555` or `gray8`. `RTGCRF_WHOLE` reads all of it again.
- `MoveDisplayCapture(capture, left, top)` moves the part of the display
  read, or says where the buffer read is seen, for the pointer and the
  films over it.
- `CloseDisplayCapture(capture)` gives it back; before the board is
  deleted.

**What a capture of the display reads** is what the glass shows: the
bands - a screen scaled, or flipped between its two buffers - each video
layer's film where the picture has its key, the overlay, and the
pointer when asked, whoever lays them, black while the board is blank.
Only the rectangles that changed are composed, on several cores where
they are large. A draw changes the rectangles of the display that show
it; a screen that moves, comes to the front or flips its buffers changes
the rows it covers; another mode, a blank or a mirror changes all of
it; the pointer, the overlay and a film change where each was and is. A
capture whose mode is gone - another size than the whole display it
read - answers `RTGERR_BOUNDS`, and is opened again.

**What a capture of a buffer reads** is the buffer, every draw handed on
with `RefreshRect` a change of it, whether the window is covered or
not, with the pointer and the films laid where they are seen with the
buffer at the capture's place. A buffer freed is read no more: the next
read answers `RTGERR_NO_DISPLAY`. So is a buffer given to another board
(`RehomeBitMap`): what is drawn in it is told to the new board's
captures from then on, and a capture of it is opened there; a read
running as it goes finishes from the old memory before that is given
back. A buffer given other memory
(`SwapBitMapMemory` - a window sized) changes all of it, and a read is
made wholly before the exchange or wholly after: memory as large as the
capture or larger is read from its top left, and memory smaller than the
capture is not read at all - the read answers `RTGERR_BOUNDS`, and the
capture is opened again at the buffer's new size. A recorder that
follows a window looks at its size before each read and opens the
capture again when it changed; `RTGERR_BOUNDS` is the sizing that came
between the look and the read.

Several captures may be open on a board at once, each with what changed
since its own last read, and each read from its own task while others
draw: what they draw meanwhile is in this read or the next. A board
with no capture open is not slowed by them. `C:test/Capture` reads the
display a number of times, says what changed each time and how long it
took, and writes the picture as a PPM file.

## Asking a board about itself

```zig
var info: rtg.RtgBoardInfo = .{};
const got = rb.GetBoardInfo(board, &info, @sizeOf(rtg.RtgBoardInfo));
```

`GetBoardInfo` fills an `RtgBoardInfo`: the driver and the board's name,
the mode and what it amounts to, the display memory (all, free, the
largest piece), the `RTGBF_` state flags, the `RTGBC_` operations the
board has, the brightness, how many buffers it may show, how the
picture is turned, and the colour range it is sent in. A program on the
disk may be older or newer than the ROM answering, so the structure is
passed with its size, fields are only ever added at the end, and the
answer is the bytes written: check it before trusting a field near the
end.

`GetBoardStats` does the same for `RtgBoardStats`, the counters of a board
that refreshes itself: frames, late and starved ones, refills of the
buffers it is fed from and the late ones, buffers shown, refreshes and the
ones dropped because they were for a buffer not shown, rows refreshed,
failed sends and underruns on a bus. `BoardControl(board,
RTGCTRL_RESET_STATS, 0)` starts them again, on every board - one whose
driver has no control of its own included, where it clears the library's
count of buffers shown. `RTGCTRL_SETTLED` answers once what a board
began in the background as it was made has ended - `RTGERR_NOT_SUPPORTED`
from one that began nothing of the kind. Numbers from `RTGCTRL_DRIVER`
up are a driver's own, listed with the driver in `sdk/libs/rtg/tags.zig`. The AMD board's
(`amd.0`) ask the device's power manager about the display's clocks:
`RTGCTRL_AMD_FIRMWARE` answers the manager's firmware version, and
`RTGCTRL_AMD_CLOCKS` fills an `RtgAmdClocks` with the levels the manager
offers for the display controller's, the display's, the pipes' and the
SoC's clocks, the SoC's voltage at each, and for the data fabric; the
display clock running now, as the engine reads its divider back - the
pipes' clock is not read back - and each pipe's divider of the pipes'
clock; what the board asked of the manager for what it shows (see the
board below) and what the manager answered to each - at least what was
asked, though not the clock that runs; the fabric's clock now; the
hub's watermarks the board last wrote and each of the hub's four sets as
it holds them, whether the hub lets the memory into self-refresh, and
which pipes' fetchers read with their time to urgency. Both send messages to the device, which
`C:test/Gpu CLOCKS` does with the watchdog armed. `RTGCTRL_AMD_CONTROLLER` fills an `RtgAmdController`
with the display controller's registers - the engine's own processor:
whether it runs its firmware, its boot options, its rings, the windows it
reaches memory through, its faults - and only reads (`C:test/Gpu DMCUB`).
The board starts it as it is made, and `RTGCTRL_AMD_START_CONTROLLER`
starts it again with its firmware from
`DEVS:firmware/amdgpu/` (`dcn_3_1_4_dmcub.bin`, loaded by the device's
security processor): the running controller stopped and held in reset,
the memory it runs with given - a copy of the video BIOS, its command
rings, its trace buffer and its state - its boot options set, and the
controller let out of reset and asked what it can do; `stage` says how
far that got. The memory stays the board's. `RTGCTRL_AMD_CRC` fills an
`RtgAmdCrc` with the checksum the timing generator sums over each frame
it sends, each colour's CRC over the whole picture or over the window
it is asked for (`x`, `y`, `width`, `height`, its left on four pixels) -
a test tool, the same before and after a step that should leave the
picture alone, and the same for a window of one colour wherever it
lies; the first ask switches the sum on, and one for another window
moves it, three frames waited for after. `C:test/Gpu DMCUB START` and `CRC` do
these with the watchdog armed, the start with the checksum before and
after. `RTGCTRL_AMD_EVENTS` fills an `RtgAmdEvents` with what the
engine's five hot-plug lines and the controller's notifications have
done. The lines are listened to from the board's start - each switched
on, its interrupt waiting for the opposite of what it senses and turned
at each change; the controller's outbox from the first ask once the
controller runs - its interrupt hooked and the controller told to
notify - and it stays listened to. `poke`
makes one line raise its interrupt at once, a test of the path without
a hand at the cable. `RTGCTRL_AMD_AUX` sends one AUX transaction
(`RtgAmdAux`) by the socket's channel's own AUX engine - its pad in AUX
mode, the engine taken at its arbitration register, the reply waited for
2.4 ms at the most; a socket with nothing on it answers
`RTG_AMD_AUX_UNPLUGGED` - or, `through` `RTG_AMD_AUX_BY_CONTROLLER`,
through the controller, waiting for its reply notification; the
controller serves the USB4 tunnels' channels, and answers a socket's own
channel with `RTG_AMD_AUX_REFUSED`. `RTGCTRL_AMD_USB_C` asks the
controller what a PHY's USB-C socket carries (`RtgAmdUsbC`): whether the
PHY serves USB beside the display, whether DisplayPort's alternate mode
is on on its socket, and then whether DisplayPort has all four lanes or
two beside USB. The board's look at a USB-C socket with a monitor
sensed asks the same first - a tick apart, for 200 ms at the most - until
the socket is in DisplayPort's mode; a socket still out of it has
nothing on it yet, which the log says, and is looked at again a while
later, as a socket can come into the mode later than that; a link on a
socket USB shares
has two lanes at the most. A USB-C cable without the side-band wires still brings
the socket into DisplayPort's mode and its hot-plug line up - both go
over the configuration wire - but the sink's AUX channel, which runs on
the side-band wires, never answers: no monitor is named and nothing is
shown on it. `C:test/Gpu EVENTS [LINE n]`, `AUX n [CONTROLLER]` and
`USBC [PHY n]` do these.
`RTGCTRL_AMD_EDID` reads a connector's monitor as the board's `detect`
does (`RtgAmdEdid`): whether its hot-plug line senses one, and its EDID
- over its DDC line by the engine's I2C engine on HDMI and DVI, by I2C
over its AUX channel on DisplayPort, there after the sink's and the
repeaters' capabilities, with how many transactions they took and how
long; on a DisplayPort socket with an adaptor for HDMI or DVI, what the
adaptor is and the fastest TMDS clock it takes, and the EDID over the
DDC line by the I2C engine - with the engine's registers before and
after; `C:test/Gpu EDID [CONNECTOR n]`. `RTGCTRL_AMD_PIPE` takes the
board's pipe down and brings it up again in the mode it is in
(`RtgAmdPipe`): an HDMI monitor muted, the timing generator stopped, the
link's front end let go, then the PHY switched off and its PLL powered
down by the video BIOS's command tables - the transmitter's and the
pixel clock's, which on this engine the display controller runs - and
all of it the other way, the front end's
stream set up by the encoder's table. Nothing new is chosen: the
timing generator keeps its timing, the pixel clock is the mode's, and
the stream's kind, deep colour and packets are put back as they were
read; HDMI and DVI on a single link up to 340 MHz, RGB or 4:4:4. On a
DisplayPort monitor the link alone goes down and comes up, the timing
generator running on from the display's reference clock: the stream
blanked at a vertical blank, the sink told to sleep and the PHY switched
off; then the PHY on, the sink woken and the link trained again at the
rate and lanes it had - clock recovery and equalization, the lanes'
drive set by the transmitter's table as the sink asks for it - and the
stream sent again with its M and N. `training` says how that went: the
rate, lanes, the repeaters it goes through, pattern and drive, the
attempts and their rounds, how long it took and the sink's status after
it. A link that does not train is sent the stream nonetheless, as some
sinks show it (`RTGERR_IO`); 8b/10b links, through repeaters on the
cable in transparent mode - the mode every repeater has, which passes
the training through to the sink - into which each look and each
training put them. A flip waits while the pipe is
down. `C:test/Gpu CYCLE` does it with the watchdog armed, the picture's
checksum before and after; on the NucBox the pipe is down and up again
in a quarter of a second on HDMI, and a DELL U2715H's link on DisplayPort
1 - HBR2 on four lanes - in 0.63 s, trained in one attempt of three
rounds of clock recovery and two of equalization, the drive the
firmware's (swing 3, no pre-emphasis), the picture the same and the
sink's lanes locked after; a screen on the USB-C socket's, through the
repeater on the machine's side - RBR on four lanes - in 0.15 s, trained
in one attempt of two rounds of clock recovery and one of equalization.
The training's short waits - for the
controller to take a table, for the sink's reply, for the sink's read
interval - are spun on the machine's clock, as every wait of the
driver's under the system's tick is, rather than kept by the tick.
`RTGCTRL_AMD_MODE` fills an `RtgAmdPipe` with what the last mode set did
(see the board below): the picture's size, the link's kind, the clocks,
how far it got, how long the pipe was down, and whether the fetcher or
the output ran short of pixels in the three frames after it - on
DisplayPort also the link's training and the AUX channel of the sink.
`C:test/Gpu MODES [HOLD n]` shows every mode the board offers in turn,
each with a test picture of its size, and prints that and the picture's
checksum for each, holds it `n` seconds and says whether any fetcher or
pipe of the display ran short of pixels meanwhile, then puts the board
back in the mode it was in. `MODES`, `CRC`, `SLEEP` and `RANGE` take
`BOARD name` for a board other than `amd.0`.

The numbers say a lot about a picture that misbehaves. A part of the glass
that is out of date while `refreshes` stands still was never handed on; one
while `refreshes_dropped` climbs was handed on for the wrong buffer.

## Settings: `display.prefs`

What a user has chosen for the displays is kept in one file,
`ENVARC:Sys/display.prefs`, and `ENV:Sys/display.prefs` for the running
system. rtg.library reads and writes it itself; `C:SetPrefs` hands it
over at boot with the other settings files. A line is for a device or
for an output:

```
DEVICE=pci.01:00.0 DRIVER=OFF
OUTPUT=amd.0 MONITOR=DEL:A0C4:00012345 MODE=2560x1440@60 FIRST=YES MIRROR=X BRIGHTNESS=80
OUTPUT=jh7110.0 TIMINGS=148500000,1920,88,44,148,1080,4,5,36,+H,+V
```

| Key | Of | Means |
|---|---|---|
| `DEVICE` | device | the device's name, as `Rtg DEVICES` shows it |
| `DRIVER` | device | `OFF`: no driver from the disk is bound to it |
| `BUFFERS` | device | the most pictures at once on each of its boards (`RTGA_Buffers`) |
| `COMPOSE` | device | `YES` or `NO`: whether each window draws into a buffer of its own (`RTGA_Compose`) |
| `OUTPUT` | output | the board's name |
| `MONITOR` | output | the monitor the line is for: maker, product and serial, as the monitor says them |
| `MODE` | output | the mode the board comes up in: `WIDTHxHEIGHT` or `WIDTHxHEIGHT@HZ` |
| `FIRST` | output | `YES`: this board is the first, the machine's display |
| `MIRROR` | output | `X`, `Y`, `XY` or `NONE` |
| `BRIGHTNESS` | output | 0 to 100 |
| `RANGE` | output | `FULL` or `LIMITED`: the colour range sent, for a television |
| `PLACE` | output | `X,Y`: where the display's top left stands on the desk the pointer goes across, in pixels, either below 0 where need be |
| `TIMINGS` | output | for a monitor that says nothing of itself: the pixel clock in Hz, the width, front porch, sync and back porch, the same four in lines, `+H` or `-H`, `+V` or `-V` |

**A line is for the monitor it names.** With another monitor on that
output the line is passed over, and that monitor comes up in the mode
it prefers; when the first one is back, so is its line. An output may
have a line for each monitor it was set up with. A line without
`MONITOR` is a panel's, and on a connector it is for whatever is there
that has no line of its own.

**What a line does.**

- `MODE` makes that mode the board's default where the board has it:
  `FindBoardMode` and `BestBoardMode` with everything left open answer
  it. intuition.library puts the display in it - at once, every screen
  on it made again in the mode's size, and for a display with no screen
  when its first opens. A line that names a mode the board has not got
  leaves the display as it is; one that names none puts it in the mode
  its monitor prefers.
- `TIMINGS` are added as a mode, and the default, where the monitor
  names no mode the board can make.
- `MIRROR` and `BRIGHTNESS` are set at once, as `MirrorBoard` and
  `SetBoardBrightness` set them.
- `RANGE` is the board's `color_range` (`RTGRANGE_FULL`,
  `RTGRANGE_LIMITED`; `RTGRANGE_AUTO` without the key: what the monitor
  asks for). A board whose driver sends the range asked for says
  `RTGBC_COLOR_RANGE`, and is shown again when it changes.
- `FIRST` puts the board in front of every other on the library's
  list, so `NextBoard(null)` answers it. One board is the first.
- `PLACE` is where intuition.library stands the display on its desk
  (`place_x`, `place_y` with `RTGSET_PLACE`): it reads the line in
  force, and a line that moves the display raises the board's changes,
  so that it is told. A display whose line has none stands beside the
  others, from the desk's 0,0, in the order of the boards.
- A device's line is put in front of the device's tags for the driver
  the device is offered to next; a device a driver already has keeps
  the tags it was offered with. `DRIVER=OFF` leaves the device to the
  picture its firmware lit.

What a board cannot do - a mode its monitor has not got, a brightness
with no backlight to set - stays in its line and does nothing.

**The calls.**

```zig
// The file, in place of what the library holds, applied to the boards.
_ = rb.LoadBoardSettings(null); // ENV:Sys/display.prefs

// One output's line, read, changed and kept.
var line: rtg.RtgSettings = .{};
_ = rb.GetBoardSettings(board, &line, @sizeOf(rtg.RtgSettings));
line.flags |= rtg.RTGSET_MIRROR | rtg.RTGSET_MIRROR_X;
if (rb.SetBoardSettings(board, &line) == rtg.errors.RTGERR_OK) {
    _ = rb.SaveBoardSettings(null);
    _ = rb.SaveBoardSettings(rtg.RTG_SETTINGS_ENVARC);
}
```

`GetBoardSettings` answers the line in force for the board - the one
for the monitor on it now, else the one that names none - as an
`RtgSettings`: a flag for each key the line has (`RTGSET_MODE`,
`RTGSET_MIRROR`, ...), and the values. `SetBoardSettings` makes a
structure the board's line for the monitor that is there and applies
it; a structure whose flags are all clear takes the line away.
`SetRtgDeviceDriver(name, on)` writes a device's `DRIVER`.
`LoadBoardSettings` answers `RTGERR_BAD_ARG` where a line could not be
read - that line is passed over and named on the system's log, the
others are in force - and `RTGERR_NO_FILE` where there is no file.
Both file calls need a Process.

## Errors

The calls that answer with a status answer an `RTGERR_` code: 0 is
`RTGERR_OK`, everything else is below zero, and `RtgErrorText` gives any
code in words. The calls that answer with a pointer - `AllocBitMap`,
`AttachBitMap`, `OpenVideoLayer`, and a driver's `CreateBoard`,
`OpenTransport` and `AddRtgDevice` - answer null for whatever went
wrong; each one's contract says what that can be.

# Writing a driver

## What a driver is

A driver is a module of its own, and all it is to the library is a
description: an `RtgDriverSpec` behind a ROM tag of type `.rtg_driver`
(`ResidentRtgDriver`, `sdk/libs/rtg/drivers.zig`). The tag has no init
routine and no start class, so exec starts nothing of the module.
rtg.library reads the tags of that type at its own init and puts each
description on its list (`AddRtgDriver`):

```zig
const driver_ops = rtg.RtgDriverOps{ .attach = &attach };

/// What it takes: a panel on LCD_CAM.
const matches = [_]rtg.RtgMatch{
    .{ .fields = rtg.drivers.RTGMATCH_BUS, .bus = st.BUS_LCD },
    .{},
};

export const rtg_mine_tag: rtg.ResidentRtgDriver linksection(".resident") = .{
    .resident = .{
        .match_tag = @ptrCast(&rtg_mine_tag),
        .version = 1,
        .type = .rtg_driver,
        .name = "rtg-mine",
        .id_string = VERSION_STRING[1..],
    },
    .spec = .{
        .name = "mine",
        .id_string = VERSION_STRING[1..],
        .version = 1,
        .revision = REVISION,
        .kind = rtg.drivers.RTGDT_BOARD,
        .matches = &matches,
        .ops = &driver_ops,
        .state_size = @sizeOf(State),
    },
};
```

`kind` says what it makes: boards (`RTGDT_BOARD`), buses for other
drivers' parts (`RTGDT_TRANSPORT`, below), or both. `priority` places
it on the list, where it decides between drivers that take a device
alike.

**The driver's node** is an `RtgDriver` the library makes for the
description. Every op is handed it, or a board that names it
(`board.driver`), and it carries what a driver works with: exec
(`sys_base`), rtg.library as a driver calls it (`rtg_base`),
expansion.library where the machine has it (`expansion_base`), and the
driver's own state. A driver calls exec only through `sys_base`, and
rtg.library only through `rtg_base`.

## What it takes, and when it is asked

**What a driver takes** is its table of `RtgMatch` entries, ended by an
entry with no fields: a part's chip (`RTGMATCH_CHIP`), a part's bus
(`RTGMATCH_BUS`), a function's vendor and device on PCI
(`RTGMATCH_VENDOR`, `RTGMATCH_DEVICE`), its class (`RTGMATCH_CLASS`,
compared under `class_mask`). Every field an entry counts has to be the
device's. A driver for one controller names the chip; a driver for a
family names the bus, and reads what makes one panel differ from the
next from the part's tags.

**A device is offered to the drivers** by `BindRtgDrivers`. Each device
no driver has goes to the drivers whose table names it, the closest
first: one that names the part's chip, or a function's vendor and
device, before one that names only its bus or its class; among those as
close, the driver higher on the list. A driver looks at the hardware and
makes a board for each output it finds, or declines - a bridge with no
monitor behind it, a display that is not there - and the next driver is
asked. The first that takes the device has it for good. A device no
driver takes stays on the list, and is offered again at the next call.

**A firmware's picture.** A firmware may have lit a display before the
system started: its framebuffer is a panel part of its own, which a
driver of plain framebuffers (`fw`) takes and shows. Where the card
behind it is a function on PCI the library knows it lies behind
(`RtgDeviceInfo.behind`), a driver for that card is offered the
function with `RTGA_Adopt` in its tags: the firmware's board is there,
and the framebuffer may be taken over rather than the display brought
up from cold. Once that driver has made a board of its own, the
firmware's board is gone (`RTGBF_GONE`): its driver lets go of the
framebuffer, the walk passes it over, and its handle stays good.

## In the ROM or on the disk

The same source makes either. A board's ROM names the drivers it
carries in its `romtags.zig`; a file in `DEVS:gfxdrv/` is the same
module built as a load file, which `build/disk.zig` lists
(`gfx_on_disk`) with the chips it is built for. As a file it needs an
entry - whoever runs it is told it is a driver - and its `$VER:`
string; both are exported only where the module is not in a ROM:

```zig
/// Whether this is a ROM's copy: the kernel's root lists the ROM's
/// modules, a file's does not.
const in_rom = @hasDecl(@import("root"), "rom_modules");

fn programEntry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    exec.kprintf(sys, "%s is a display driver, not a command\n", .{@as([*:0]const u8, DRIVER_NAME)});
    return 20;
}

const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

comptime {
    if (!in_rom and !@import("builtin").is_test) {
        @export(&programEntry, .{ .name = "_program_entry" });
        @export(&version_tag, .{ .name = "version_tag" });
    }
}
```

A file is built against the SDK alone, so a driver keeps nothing in
module variables either way, and reads a chip's facts through calls -
exec's `UptimeUs` and `SpinUs` for time, the library's `RtgDelay` for
a wait, not the SDK's copy of a register the kernel set up.

`LoadRtgDrivers` - which `C:BindDrivers` calls in the startup-sequence,
before the desktop opens - reads the ROM tag out of each file without
loading it, loads the ones whose table names a device of this machine
that no driver has, puts their descriptions on the list with the
file's segments (`AddRtgDriver(spec, seg_list)`), and binds the drivers
again. Nothing is loaded for a display the machine has not got, a file
whose driver's name is on the list already is passed over - the ROM's
is the one used - and a device whose settings line says `DRIVER=OFF`
loads nothing.

A driver that hangs the machine as it is bound would hang every start.
Before a file is loaded the driver's name is written to
`ENVARC:Sys/display.trying`, and the file's handler is asked to put it
on the medium at once (ACTION_FLUSH), so a driver that stops the
machine the moment it is loaded still leaves its name. `C:Rtg TRIED`,
which the startup-sequence runs once the desktop is up, waits until
every board has settled (`RTGCTRL_SETTLED`) - a board that starts
part of its hardware in a process of its own, beside the desktop, is
back once that process has ended - and then takes the names of the
drivers that are on the list out of it again. A name left there is a
driver that did not come back: it is passed over, the system's log says
so, and `C:Rtg RETRY` tries it again.

## What a driver keeps

What a driver keeps is the library's to allocate, so the module keeps
nothing in its own image:

- `state_size` bytes behind the node, cleared when the driver joins the
  list: what is the driver's and not one board's. `driver.state` points
  at them, and is null for a driver that asks for none.
- `RtgBoardSpec.instance_size` bytes with each board, cleared and freed
  with the handle: a board's `instance`. A transport driver says in its
  description (`instance_size`) how many bytes it keeps with a bus.

A driver whose interrupts read its node or its instances sets
`RTGDF_INTERNAL_INSTANCE`, and all of them are put in internal memory,
where an interrupt reads them without queueing behind the display's own
memory traffic.

An op runs on its caller's stack, and the library's own tasks have the
standard one, as a program the shell starts has: 32 KiB on a 64-bit
machine, 16 KiB on a 32-bit one. Its monitor task calls `detect`,
`check_mode` and `show` for a monitor that came; each board's frames
task calls `flip`. A driver whose sums take more than that keeps the
room for them with the board.

## `attach`: making the boards

```zig
fn attach(driver: *rtg.RtgDriver, device: *rtg.RtgDevice, tag_list: ?[*]const TagItem) callconv(.c) i32 {
    const rb = driver.rtg_base;
    const width: u32 = @truncate(rb.GetRtgTagData(rtg.tags.RTGA_Width, 0, tag_list));
    if (width == 0) return rtg.errors.RTGERR_BAD_TAGS;
    const board = rb.CreateBoard(driver, device, &.{
        .ops = &ops,
        .instance_size = @sizeOf(Panel),
    }) orelse return rtg.errors.RTGERR_NO_MEMORY;
    const panel: *Panel = @ptrCast(@alignCast(board.instance.?));
    const code = bringUp(panel, tag_list);
    if (code != rtg.errors.RTGERR_OK) {
        rb.DeleteBoard(board);
        return code;
    }
    ...
    return rtg.errors.RTGERR_OK;
}
```

`attach` is called with the driver's node, a device its table names
and the device's tags - a part's own, behind whatever its settings line
puts in front of them; for a function on PCI only what the library and
the settings add, since the function says what it is by itself
(`device.pci`). The driver makes a board for each output with
`CreateBoard`, handing over an `RtgBoardSpec`: the board's ops, what the
output is called, the size of its instance, what is true of it from the
start (`RTGBF_STREAMING`), where its buffers come from, which output it
is, and what its hardware does that its ops do not say (`caps`: the
axes its `mirror` turns, the colour range its `show` sends). It then
fills the board in - its modes, each added with `AddBoardMode`, its
info, its display memory in `board.region` where the description left
that open - and answers `RTGERR_OK`: the boards join the list, each
named as it does. On any other answer the driver has given back what it
took and deleted the boards it made (`DeleteBoard`), and the library
asks the next driver. A panel on a bus opens the bus first
(`OpenTransport(driver, device)`) and closes it when its bring-up fails
and from its board's `destroy` (`CloseTransport`).

`detach` is called when a device is taken from the driver
(`RemRtgDevice`): the library has marked its boards gone, and the driver
stops the hardware.

The tags below `RTGA_DriverBase` mean the same to every driver
(`sdk/libs/rtg/tags.zig`). The library reads the alignment, the
brightness, whether the display starts on and whether its screens'
windows are composed; the format, the pitch and the buffers are the
driver's to read from the same list, and a part's reset and the time it
is then given (`RTGA_ResetMillis`, `RTGA_SettleMillis`) with its lines
(`PART_PinReset` and the others of the part), which it takes and drives
through expansion.library (`ClaimBoardPin`, `SetBoardPin`) whether each
is a pad of the chip or a pin of the IO expander. Above `RTGA_DriverBase`
each driver has a block of 64 of its own, listed in
`sdk/libs/rtg/tags.zig` so that two never claim one. `GetRtgTagData`
reads a tag, so a driver need open nothing but the library.

A panel's bring-up - the commands its maker gives - is
`RTGA_InitSequence` and `RTGA_InitLength`, steps a board's list writes
with `dcsStep` of `src/boards/panelsequence.zig`: the command, the
number of its parameters, the milliseconds to wait after it, then the
parameters. `RunPanelSequence(sequence, length, &hook)` looks at the
whole sequence before anything is sent - one written wrong is
`RTGERR_BAD_TAGS`, and the panel is never left half brought up by it -
then calls the driver's hook for each step with an `RtgPanelStep` and
waits the step's wait. The hook sends the step the driver's way, on a
bus (`TxParam`) or through a DSI host. A driver's own waits while it
brings its hardware up - a reset held, a part settling, a PLL locking -
are `RtgDelay(micros)`, which gives the CPU to other tasks.

## Display memory

A board's buffers come out of its region, an `RtgRegion` the driver
fills in:

- a stretch of memory the board reads (`base`, `size`), which the
  library hands buffers out of and takes back; or
- with `RTGRF_SYSTEM_MEMORY`, no stretch at all: each buffer is taken
  from exec's memory (external first) when it is allocated and given
  back when it is freed, and `size` is the most the buffers may hold
  together. So memory is spent only on the pictures that exist. With
  `RTGRF_DMA_MEMORY` as well, the buffers come only from memory a DMA
  engine reaches (`MEMF_DMA`), for a display that reads nothing else -
  on the 64-bit machines what is below 4 GiB.

`RTGRF_CPU_CACHED` says the CPU reaches the region through a cache the
display does not see: a buffer from it is `RTGBMF_CACHED`, and what is
written into it is handed on (`refresh`). With `RTGRF_WRITE_BACK` the
library writes each rectangle handed on back out of the caches itself
(`CachePreDMA`) - a rectangle at least half a row wide as its rows in
one stretch, a narrower one a row at a time - before it calls
`refresh`, which a display that needs nothing more leaves out.
`RTGRF_ADOPTED` says the memory is somebody else's -
a firmware's framebuffer - and not the driver's to free. The alignment
is a cache line unless the part asks for more (`RTGA_Alignment`); how
many buffers a region on the system's memory allows is the part's
`RTGA_Buffers`.

`RehomeBitMap` moves a buffer between boards; where the two regions
are both on the system's memory and the new one reads what the old one
did, nothing is copied.

## A panel's timings

A panel's timings are one block of the common tags: `RTGA_Width` and
`RTGA_Height`, `RTGA_PixelClock`, the sync pulses and the porches each
way (`RTGA_HSyncPulse`, `RTGA_HBackPorch`, `RTGA_HFrontPorch` and the
three for the vertical) and `RTGA_TimingFlags` - the pulses' polarity,
the data enable's level and the pixel clock's edge (`RTGTM_*`).
`ReadTimingTags` reads the block into an `RtgTimings`, and refuses a
list with no size and one that names a clock without both sync pulses.
A display with no clock of its own - a controller behind a bus - is its
size alone. `AddBoardMode(board, &timings, format, flags)` makes a mode
of timings: the library names it, numbers it, works out its refresh and
keeps the timings, which the driver is handed again with the mode when
the board is put in it. The first mode added is the board's default
until one is added with `RTGMF_DEFAULT`; a mode a quarter turn round is
added with `RTGMF_TURNED`.

```zig
var timings: rtg.RtgTimings = .{};
if (!rb.ReadTimingTags(tag_list, &timings)) return rtg.errors.RTGERR_BAD_TAGS;
_ = rb.AddBoardMode(board, &timings, @intFromEnum(rtg.PixelFormat.rgb565), rtg.modes.RTGMF_DEFAULT);
```

## A board with a connector

A board with a connector fills two more slots, and the library makes
its modes. `detect(board, asked)` says whether a monitor is on the
connector (`asked.present`) and reads the blocks of its EDID into the
library's buffer (`asked.edid`, `asked.edid_max`, `asked.edid_size`);
it is called in a task, with the board's lock held, and may wait - as
the board joins the list, and on the library's own task when the driver
says `MonitorChanged(board)`, from its hot-plug interrupt or from a
task of its own that looks at the port. A look that finds what the last
one found changes nothing, so a driver whose connector has no interrupt
may say it now and then - or say in its description how many frames go
by between two looks (`RtgBoardSpec.look_frames`), which `FrameDone`
then asks for. Such a connector's looks settle while the board shows:
a monitor come or gone is taken to have at the second look in a row
that finds it, and the EDID of a monitor that gave none is asked for at
three looks, not at every one (`asked.edid_max` is 0 after that). A
monitor whose EDID the last look kept need not be read again: the
library's buffer still holds it, and `asked.edid_known` says how many
bytes, which the driver may answer as `asked.edid_size`. A driver that
senses a monitor it cannot read yet - a socket not yet in the mode its
link needs, an EDID that does not answer yet - says so (`asked.again`):
where no frames look at the connector, the library looks again a
quarter of a second later, then twice as long after each look, six
times at most, and the log says when the monitor answered or that it
never did. `check_mode(board, timings)` says whether the
board can make a timing - its clock, what its registers hold - and is
asked of every timing the monitor names. The description says which
pixel format a monitor's modes are made in (`RtgBoardSpec.format`). The
modes such a driver adds itself stand while the monitor names none.

`show` is called again for the mode the board is in when another
monitor came that takes it, with `RTGSHOW_MODE_CHANGED` and the bands
the board shows: the driver brings the link up again, with the timings
handed over then, and goes on showing what it showed.

`FindStandardTimings(width, height, refresh_hz, &timings)` answers the
standard's timings for a size at a refresh - CEA-861's, with its number
in `vic`, or VESA's - for a driver that has a size and no monitor's
word for it. For a link that names its mode to the monitor and carries
sound, two calls more: `BuildAviInfoFrame(&timings, flags, &frame)`
writes the AVI infoframe for a mode - RGB, the picture's aspect, the
mode's number, and by `flags` a computer's picture (`RTGAVI_IT`), the
range said (`RTGAVI_RANGE_LIMITED`, `RTGAVI_RANGE_FULL`) and the number
left out (`RTGAVI_NO_VIC`) - as `RTG_AVI_BYTES` bytes the driver puts
where its link takes them; and `HdmiAudioClock(pixel_clock_hz,
sample_rate, &n, &cts)` answers the two numbers a monitor rebuilds the
sample clock from. A monitor's own controls - its brightness above all
(`RTGVCP_BRIGHTNESS`), by MCCS's codes - are asked for and set over its
DDC with DDC/CI: `GetMonitorControl(code, &hook, &value, &most)` and
`SetMonitorControl(code, value, &hook)` write the messages, wait the
40 ms the monitor takes to answer and the 50 ms it wants after a
setting, and check its answer; the driver's hook moves the bytes, each
`RtgDdcTransfer` a transaction of its own to the monitor at 0x37 on
the bus, so a driver's `set_brightness` and `brightness` are the two
calls and a hook on its I2C master. A board whose `show` sends the colour range its info
asks for (`RtgBoardInfo.color_range`) says `RTGBC_COLOR_RANGE` in its
description, and is shown again when the range changes.

## How the picture reaches the glass

A driver says it by what it fills in, and writes no compositor whichever
it is: the bands, the overlay, the pointer, mirroring and blanking are
the library's wherever the hardware does not do them.

**Read straight from the buffers.** A display that reads the shown
buffers itself says how many bands it reads so, in its board's
description (`direct_bands`: 1 is one whole buffer, more for bands as
they are shown). `show` is handed the bands with `RTGSHOW_DIRECT`, and
`refresh(board, bitmap, rect)` a rectangle written into any of the
board's buffers, to be told to the display - written back out of the
cache already where the region says `RTGRF_WRITE_BACK`.

**A picture of its own.** A display with a picture of its own - a
controller's memory behind a bus, an emulator's copy, a frame of the
driver's that a stream reads - fills in `update(board, rect)`: this
rectangle of the display changed. It fetches the rectangle's pixels with
`ComposeLines(board, rect, into, pitch)` and delivers them. The library
composes that picture: each line from the band that covers it, scaled
where its buffer is of another width, the overlay and the pointer over
them, mirrored where the hardware does not, black while the board is
blank. So such a board has bands, an overlay and a pointer its driver
wrote none of, and `update` is all the driver is asked - for what was
drawn (`RefreshRect`), and for the rectangles a pointer or an overlay
left and came to. `update` runs with the board's compose lock held, in
the task that drew or moved the pointer.

A board with both is shown direct for as long as nothing lies over the
picture: no more bands than its display reads, no overlay, no pointer
the library lays. When that changes the library asks for the show again
the other way.

**Flipped.** A display that must never read a buffer anybody draws in -
it reads RAM past the caches, or its picture is copied into while it is
read - fills in `flip(board, frame)`: read this frame from the next
blanking on. The library then keeps two frames for the board, each a
picture of the mode it is in, taken from where the board's buffers come
from and beside what the board may hold of those. It notes what is
written as rectangles, and a task of the board's makes the next picture
in the frame the display is not reading - what was noted since the last
one, and what went into that one - hands it on (`refresh`, with the
frame as the buffer), calls `flip`, and waits for the frame before the
one read until then is written again. So such a driver starts the
display on a frame, hands a frame on, and flips. `flip` answers
`RTGERR_OK` once the display is told, and the library waits a frame;
`RTGFLIP_TAKEN` where the driver has itself seen the display take the
frame, and the library waits for nothing. On an error the display reads
what it read, and the next picture is made whole. With
`RTGSHOW_MODE_CHANGED`, `show` on such a board is handed the first frame
(`what.frame`), the whole picture made in it: the display is started
reading that. Without the flag `show` has nothing to do: the picture
reaches the display through `flip`.

Where the frames are memory only the driver can get - a device's own, a
firmware's framebuffer - it fills in `frames(board, mode, into)` and
hands two over, each described as a buffer is; the two may be one and
the same, and the display then reads the frame the pictures are made
in. A board that says `RTGBF_DIRECT_FLIP` reads a whole buffer in place
of a frame: where a program shows one buffer after another and draws in
none while it is shown, with nothing of the library's over the picture,
`flip` is handed the buffer itself and nothing is copied. An AMD display
reads it through a page table of the display engine's own in the
device's memory: the buffer's pages mapped as it is first flipped to,
each entry snooped, so the engine sees what the CPU's caches hold and
nothing is written back before; rows of another length than the
frames' are told to the fetcher with the buffer's address at the same
update. `C:test/Gpu DIRECT` shows two pictures in turn in the board's
mode and in another of another row length, each against the same
picture made in a frame; on the NucBox at 2560x1440 and 1920x1080 all
eight are the same, the fetcher reading the buffers themselves in all
the shows it should, and again after the monitor slept through two
mode sets. A board whose
planes scale says `RTGBF_SCALES`, and is handed bands whose buffers are
not the mode's size. A flipped board whose display reads bands too
(`direct_bands` 2 or more) is handed them with `RTGSHOW_DIRECT` once the
program draws in none of them while they are shown and nothing of the
library's lies over the picture; a show it refuses is asked again
without the flag, and the bands are made in a frame.

`CopyRect` and `CopyRects` into a buffer a flipped board shows wait
while a picture is made of it, and a picture waits for them: a window's
next frame copied in all at once is never seen half old and half new.

## `show`

`show(board, what)` is the one op for what is on the glass. `what` is an
`RtgShow`: the mode and its timings, the bands (`bands`, `count`; none
is nothing shown), and `flags`. With `RTGSHOW_MODE_CHANGED` the board is
to be put in `what.mode` first - it was in another, in none, or its
monitor changed - and without it the mode is the one the board is in and
only the picture changes. The bands are checked: each buffer is the
board's, displayable, and of the mode's width, row length and format,
or scaled where the board scales. With `RTGSHOW_DIRECT` the display is
to read the bands itself, never more of them than the description's
`direct_bands`. Without it the board shows its own picture: the library
has the new bands in place, and the driver fetches the whole picture
with `ComposeLines` and delivers it before it answers.

A `show` without `RTGSHOW_MODE_CHANGED` that answers an error has left
the board reading what it read and kept nothing of what it was handed:
the library leaves its marks, and the caller may free the buffer
refused. One with it that answers an error leaves the board showing
nothing; the library then asks for the mode before and what was shown
in it, again with `RTGSHOW_MODE_CHANGED`, and where that fails too holds
the board to be in no mode. The library writes the board's `info` once
the op has answered; a driver stores nothing there. `show` is called
with the board's lock and its compose lock held, so one runs on a board
at a time, nothing is handed on meanwhile, and a driver needs no lock of
its own for either.

## Frames

A driver whose display raises an interrupt as a frame ends calls
`FrameDone(board)` in it, once a frame. The library counts the frame
and wakes the tasks that wait for one; a driver has no wait of its own,
and one that must wait out a frame itself - a flip that returns when
the new picture is read - calls `WaitVBlank` as a program does, which
may be done inside `show`. A driver with no such interrupt calls
nothing: its board is waited for by the clock. Where the description
says `look_frames`, every so many frames `FrameDone` also has the
connector looked at.

## The board's slots

`RtgBoardOps` is a table of slots, each one an operation the board has.
A slot left null is one it has not got: the call answers
`RTGERR_NOT_SUPPORTED`, or the library does it where it can, and the
board's `RTGBC_` bit says which. The library checks and clips before it
calls a slot, so a driver is never given a rectangle outside the buffer
or a band list out of order. The pointer, the overlay, the engine and
the video layers are each a table of their own, named in `RtgBoardOps`
or left null.

| Slot | What it does |
|---|---|
| `destroy` | undo what attach did for the board; called last, after the buffers are gone |
| `show` | what is on the glass: the mode where it changed, and one buffer, several in bands of lines (display line `y` of a band shows its buffer's row `y - origin`, its first row where the band repeats one), or none |
| `detect`, `check_mode` | a connector: what is on it, and whether the board can make a timing |
| `refresh` | a rectangle of a buffer was written, shown or not: tell the display, or write it back out of the cache where the library does not (`RTGRF_WRITE_BACK`) |
| `update` | a rectangle of the display's own picture changed: fetch it (`ComposeLines`) and deliver it |
| `flip` | the display is flipped between two frames the library makes its pictures in: read this one from the next blanking on |
| `frames` | a flipped board's two frames, where they are memory only the driver can get |
| `power` | the display asleep and awake again - and blank, on a board the library composes nothing for; without it the library blanks and the board never sleeps |
| `set_brightness` | the backlight, with how many levels it has in the board's description (`brightness_steps`) |
| `brightness` | the brightness read from a display that keeps one by itself, a monitor; without it the brightness is what the library last set |
| `audio` | the link's side of the sound it carries (`SetBoardAudio`): the numbers the monitor rebuilds the sample clock from, the audio infoframe, the sample packets on - or off again |
| `mirror` | mirroring the picture in the board's own hardware, for the axes the description names (`caps`); the library mirrors the rest of a picture it composes |
| `stats`, `control` | the counters, and the driver's own requests |
| `pointer` (`RtgPointerOps`: `set`, `move`, `show`) | a pointer the board lays itself |
| `overlay` (`RtgOverlayOps`: `set`, `move`) | a second image under the pointer, laid by the board itself |
| `engine` (`RtgEngineOps`: `fill_rect`, `copy_rect`, `copy_rects`, `blit_template`, `blit_pattern`, `blend_pixels`, `blend_rect`, `scale_pixels`) | the engine, each slot on its own |
| `video` (`RtgVideoOps`: `open`, `close`, `show`, `move`) | a video layer |

## A bus: transports

A display that is not wired straight to the pixels sits on a bus, and
the bus is a **transport** of its own, made by its own driver. The
panel's driver asks for the bus its device sits on
(`OpenTransport(driver, device)`), and the transport driver whose table
names that bus (`RTGDT_TRANSPORT`, matching by `RTGMATCH_BUS`) makes it
from the device's tags in its `create_transport`: the library has
allocated the handle and the description's `instance_size` behind it,
and the driver fills in the handle's ops. So the same panel controller
can be on more than one kind of bus, and the same bus can carry more
than one kind of panel.

A transport sends a command and its parameters (`TxParam`), a command
and a run of pixels (`TxColor`), or asks and reads back (`RxParam`); a
command below zero sends the parameters alone. Each call comes back
when its bytes have gone, so the caller's memory is its own again. All
of these are the drivers' calls: it is the panel's driver that talks
over the bus. `CloseTransport` gives the bus back, and the transport's
`destroy` undoes what its create did.

## A device nothing can find

A display that is neither a panel of the board's list nor a function on
PCI is put on the list by whoever found it: `AddRtgDevice(tags)`, with
the tags a panel part has (`PART_Chip`, `PART_Bus`, `RTGA_*`), offers
it at once, and `RemRtgDevice` takes it away again. Its boards are then
marked as gone and its driver's `detach` is called to stop the
hardware.

# The displays of these machines

## The boards

| Board | Driver | How it is fed | Bands |
|---|---|---|---|
| Waveshare 7B, 7" 1024 x 600 | `rgb` | LCD_CAM streams pixels from three small buffers in internal memory; a DMA channel copies the picture from PSRAM into each one as the panel finishes it | a copy descriptor per display line, each from the row its band shows; changed at a frame's start |
| LCDwiki ES3C35P, 3.5" 480 x 320 | `dcs` on `qspi` | the controller keeps its own picture; the rectangle that changed is sent over SPI, widened to the controller's alignment, in bands of rows, each pixel's two bytes swapped on the way | composed by rtg.library: each line fetched from the band that covers it |
| Olimex ESP32-P4-PC with MIPI-LCD2.8, 480 x 640 | `dsi` | the DSI bridge takes the picture straight out of PSRAM by DMA, a chain of blocks a frame; the DMA's interrupt starts the next; fills, blends and scales on the PPA, copies on the 2D-DMA | a DMA block for each band's run of rows, one a line for a band that repeats its row; changed at a frame's end |
| CrowPanel 10.1", 1024 x 600 | `dsi` | as the ESP32-P4-PC's | as the ESP32-P4-PC's |
| Olimex ESP32-P4-PC on HDMI, 1360 x 768, 1280 x 720, 1024 x 768 or 800 x 600 | `dsi` | an RGB888 copy of what is shown, which the bridge takes out of PSRAM as above; a rectangle that changed is fetched from rtg.library in RGB565 and widened into it, by the 2D-DMA where it is large | composed by rtg.library into the copy, one block of which is the chain |
| Espressif QEMU | `qemu` | the emulator's display reads memory of its own: the shown buffer while nothing lies over the picture, else a frame rtg.library composes | composed by the library into that frame |
| VisionFive 2 on HDMI, the monitor's mode | `jh7110` | the JH7110's display controller reads RAM every frame and sends it through the chip's HDMI transmitter; the driver switches on the display's power domain, its clocks and resets, reads the monitor's EDID over the transmitter's DDC, and sets the transmitter's PHY and the controller for the mode | composed by rtg.library into one of two frames, which the controller is flipped between |
| Compute Module 5 on its first HDMI port, the monitor's mode | `bcm2712` | the BCM2712's video scaler reads RAM every frame wherever its display list says the picture is, and sends it out through the pixel valve and the HDMI controller | composed by rtg.library into one of two frames, which the scaler is flipped between |
| Compute Module 4 on its first HDMI port, the firmware's mode | `bcm2711` | the BCM2711's video scaler reads RAM every frame through a display list of the driver's own on the channel the firmware feeds the port from; the pixel valve and the HDMI controller stay as the firmware set them | as the Compute Module 5's |
| a PC with an AMD display, the firmware's mode, and every mode the monitor names once its display controller runs | `amd` | the display engine that reads the framebuffer the firmware lit, flipped between that buffer and a frame of the device's own memory, both written through write-combining, or to a buffer of the machine's RAM through the engine's own page table | one whole buffer shown after another, or up to four bands - each on a pipe of its own, scaled up by a whole number - read by the engine itself; else composed by rtg.library into those two frames |
| a PC's firmware framebuffer, QEMU's q35 | `fw` | the framebuffer the UEFI firmware lit, which reads the one buffer it was given | composed by rtg.library straight into it, at the firmware's row length |
| QEMU's virt machines with `-device ramfb` | `fw` | the emulator reads the shown buffer out of RAM at every refresh of its window; the buffer's address, size, pitch and format are written to the file `etc/ramfb` of the machine's firmware configuration device | one whole buffer read by the emulator; else composed by rtg.library into a frame of the driver's |
| QEMU's virtio GPU, on a memory-mapped transport or on PCI | `virtio` | each picture is copied into the emulator's copy of a frame, and the window is told which frame to show | composed by rtg.library into one of two frames |

## The ESP32-S3's panels

**The 7B's panel is never fed straight from PSRAM**: the memory's own
refresh stalls the stream for longer than the panel's pixel buffer
lasts, and the picture slips. So the panel reads three small buffers in
internal memory (`RTGA_RGB_BounceLines` lines each), and the copy into
them runs from the panel's own interrupt, which may come two buffers'
time late before a stretch of the picture is late for a frame. Its
stream keeps its own copy for the pointer and the overlay, and it
mirrors top to bottom by sending its lines last first; it cannot turn a
line round, so it is the one board with one axis.

**The 3.5" board's controller keeps its own picture**, so there every
rectangle is sent over the bus - a pointer's move as two small ones -
and the library composes what is sent. The controller mirrors by its
scan direction, and has a mode upright and one on its side.

The ESP32-S3 has nothing that draws, so graphics.library draws
everything with the CPU there. The emulator's board reads the shown
buffer itself for as long as no pointer, no overlay and no second band
lies over the picture.

## The ESP32-P4's DSI host

**A DSI panel** is described by its part's tags: the lanes and their rate
(`RTGA_DSI_Lanes`, `RTGA_DSI_LaneRate`), the generic timing tags, the
D-PHY's supply where the chip's LDO feeds it
(`RTGA_DSI_PhyLdo`, `RTGA_DSI_PhyMillivolts`), and the panel's bring-up
(`RTGA_InitSequence`), which the library walks and the driver sends as
DCS commands in command mode after the panel's reset - its reset line,
or its own soft reset where it has none. Another panel on the
same host is another tag list. The lane rate is made by the D-PHY's PLL,
in steps of 10 and of 13 1/3 Mbit/s: a rate between two runs at the
nearest, the link's timings following the rate made, and a list whose
rate is further than 2% from any is refused with `RTGERR_BAD_TAGS`. The
DSI bridge holds 8 KB and asks for the picture in bursts, so it is fed
from PSRAM itself.

The stream reads the screens' buffers for as long as nothing lies over
the picture, and a copy of its own - which the library's picture is
fetched into - while a pointer or a dragged icon is to be seen: a
frame's memory more, made the first time. A board touched only with a
finger makes the copy when an icon is first dragged. The picture goes
into the copy through the data cache and reaches memory a whole line at
a time, so moving a pointer leaves the stream its bandwidth.

**HDMI** goes through a bridge on the same link, an LT8912B
(`CHIP_LT8912B`), whose part names its I2C unit and address instead of a
bring-up, and the sync polarity the mode's standard gives
(`RTGA_TimingFlags`). The driver takes that part only when a monitor's
EDID answers on the bridge's bus, and refuses it otherwise, so the
board's next panel part is offered - a board lists the bridge first.
The board has a connector: its modes are those of 1360 x 768,
1280 x 720 and 1024 x 768 at 60 Hz the monitor's EDID names - the
largest the default - and the part's own, 800 x 600, where it names none
of them; the connector is looked at once a second, and a monitor
pulled or plugged is seen within two - at the second look that finds
it. The
link is brought up when the board is put in a mode, in this host's
timing for the mode's size. The bridge takes RGB888 only, and this
revision of the chip sends what memory holds, so the screens stay RGB565
and the stream reads a copy of what is shown, three bytes a pixel: the
picture rtg.library composes is fetched in RGB565, a rectangle at a
time as it changes, and widened into the copy - by the 2D-DMA, which
widens RGB565 as it copies, where the rectangle is large, by the CPU
where it is small. The link stays in high speed through the blanking,
as the bridge needs, and its lanes run faster than the picture's RGB888
by a margin found for each mode: the bridge remakes the pixel clock by
how full its FIFO keeps, and a margin that holds it still for one mode
lets it hunt in another. 800 x 600, 1024 x 768 and 1280 x 720 hold at
about a third more, 1360 x 768 only at half again. One barely faster
leaves the host no room, and frames lose their syncs.

**The engine.** The `dsi` board fills with the PPA and copies with the
2D-DMA, for RGB565 buffers whose start and pitch are whole cache lines.
The engine writes memory behind the cache's back, so it is given only
the whole 64-byte lines inside a rectangle and the CPU does each row's
ragged ends: nothing outside the rectangle - another window being drawn
at the same time - is lost to a line both wrote. Rectangles the CPU
does sooner than the engine is set up - under about 32000 pixels with
the PSRAM at 80 MHz, proportionally more with a faster one, and 2048
for a blend, whose CPU mixing is far slower - a copy within one buffer
whose rectangles overlap, and a source outside the PSRAM and the
internal memory are refused, and the caller does them itself.

The blends run on the PPA's blend unit, which reads the buffer and the
picture together and writes the mix: pictures in `bgra32`, `bgr24`,
`rgb24` and `rgb565`; `rgba32` is refused, since the unit can read four
bytes only as they are, with each pair exchanged, or reversed. The scale
runs on the PPA's scaler, which mixes between pixels as `RPTAG_Smooth`
does for a picture made larger and steps its factors in sixteenths, so
it takes a job only when both sizes come out exactly - a double, one
and a half - and the picture is made no smaller either way: made
smaller, a smooth scale averages every pixel each covers, which the
scaler would skip, and the caller does it itself. The scaler scales into
a block of its own, which is then blended over the rectangle.

Every operation is finished when the call returns; the caller's task
waits for the engine's interrupt meanwhile, so the CPU is free for
others. An operation the engine has not ended within a fifth of a second
is stopped, and the CPU does what it left - of a blend, all of the
engine's part, so rows the engine had finished are mixed twice: a
refusal comes before the first pixel is written, never after.

The engine shares the PSRAM with the panel's stream, which cannot wait:
the stream is put first on the bus, and a panel that streams more than
the PSRAM leaves room for - 40 MB/s at 80 MHz, proportionally more with
a faster one - holds the engine to about 78 MB/s. With the PSRAM at
80 MHz an engine running free beside the 1024 x 600 panel starves it,
and the panel goes dark; at 200 MHz it does not.

The engine's channels are dma.resource's 2D channels 1 and 2 - send
channels 1 and 2, receive channel 1 - claimed when the board is made; a
board that cannot have them does everything in software. Channel 0, the
only one that reorders blocks and converts colour, is the JPEG codec's
(jpeg.resource), which shares the bus limit above with the engine.

## The 64-bit machines

Each of the 64-bit machines' displays has a driver of its own, which
takes the panel part of its chip or the function on PCI: `jh7110` the
JH7110's display controller (`CHIP_JH7110_DC8200`), `bcm2712` the
BCM2712's video scaler (`CHIP_BCM2712_HVS`), `bcm2711` the BCM2711's
(`CHIP_BCM2711_HVS`), `virtio` a virtio GPU
(`CHIP_VIRTIO_GPU`) and a virtio GPU's function on PCI, `fw` QEMU's
ramfb (`CHIP_QEMU_RAMFB`) and the framebuffer a firmware lit
(`CHIP_UEFI_FB`), `amd` an AMD display's function on PCI behind such a
framebuffer. Each makes a board of what it is offered, named for the
driver: QEMU's virt machine started with a virtio GPU and the ramfb has
two, `virtio.0` and `fw.0`. A driver stops its display when its device
is taken from it. Each chip's disk carries in `DEVS:gfxdrv/` the ones
built for it, and a machine's ROM those its board names - the q35
machine's only `fw`, so its virtio GPU and an AMD display are driven
from the disk.

**Memory.** All of them take their buffers from the system's memory
below 4 GiB (`RTGRF_SYSTEM_MEMORY`, `RTGRF_DMA_MEMORY`): at most as
many pictures as the part's `RTGA_Buffers` asks for, 16 on those
machines, each taken when it is allocated. So `RehomeBitMap` between
two of them copies nothing. On the VisionFive 2 the display does not
see the processor's caches, so the region is `RTGRF_CPU_CACHED` and
`RTGRF_WRITE_BACK`: the library writes every rectangle handed on back
out of the caches.

**Flipped.** An HDMI port's display reads RAM past the caches
(`jh7110`, `bcm2712`, `bcm2711`), the virtio GPU's pictures are copies the emulator
keeps (`virtio`), and an AMD display's framebuffer would be copied into
while it is read (`amd`): each is flipped between two frames the library
makes its pictures in, and a drawing is seen a frame or two after it was
made, and whole. The ramfb and a firmware's framebuffer are not flipped:
the library composes into a frame of the driver's - the firmware's
framebuffer is that frame already, and is always read - and with
nothing over the picture the ramfb reads the shown buffer itself. An
`fw` board's flip from one picture to another waits out a frame by the
clock.

**The pointer.** On the VisionFive 2 and the Compute Module 5 the
pointer is the display controller's cursor plane, which lays it over
the picture itself: the image goes into one of two buffers as ARGB,
opaque where the mask says and clear elsewhere, and a change writes the
plane's buffer, place and configuration together while the controller's
shadow registers are held - a new place is taken only with the
configuration written after it. The two buffers take turns, so the one
the plane reads is never the one written. The overlay goes into the
pictures the library makes, and on the Compute Module 5 and an AMD
display is a plane of its own under the cursor's. The virtio GPU's
pointer is the emulator's cursor; everywhere else the library lays it
in the pictures it makes.
The Compute Module 5's display mirrors in its planes, an AMD display in
the fetcher that reads its picture.

**The Compute Module 4's firmware keeps the mode.** It reads the
monitor's EDID and lights a mode on the first HDMI port before the
kernel starts; `bcm2711` has that one mode, the size the board's list
names, and changes only the scaler's display list: a list of its own on
the channel that feeds the port, with the picture, the overlay and the
cursor as three planes, the cursor and the overlay each in two buffers
that take turns as on the Compute Module 5. The firmware writes a list
of its own again when it sets the mode again - a monitor plugged in -
so the library looks at the board every thirty frames and the driver
takes the channel back where the firmware's picture is still the
board's size. The port's other blocks - the pixel valve whose interrupt
marks each frame, the HDMI controller, its packet RAM - are in the
table the part's `PART_Blocks` points at
(`sdk.hardware.bcm2711.HdmiPort`). Where the firmware fed the port from
no scaler channel, the board's list names its framebuffer instead, and
`fw` drives that.

**The firmware's picture and `amd`.** On a PC the firmware's
framebuffer is `fw.0` from the start. `amd`, loaded from the disk, is
offered the display's function on PCI with `RTGA_Adopt`; it takes it
where the framebuffer lies in that function's memory and the engine
reading it is one it knows, and declines elsewhere, leaving the picture
with `fw`. Once it has its boards, `fw.0` is gone, the framebuffer is
the lit board's first frame, intuition moves the screens over, and
audio.device moves the sound to the display's link.

**What `amd` drives, and what it needs.** `amd` drives a display engine
of version 3.1.4 - the NucBox's Radeon 780M has one - as a board of each
connector the video BIOS lists, made in the BIOS's order so that a
board's name stays with its socket whatever is plugged in, and labelled
by its kind, numbered where the BIOS lists more than one of it: on the
NucBox K6 `amd.0` "DP 1", `amd.1` "HDMI" and `amd.2` "DP 2". The board
of the connector the firmware lit takes over its picture
(`RTGBF_ADOPTED`), so the library lists it first; its own mode, for
while no monitor names one, is that picture: its pipe goes on scanning
it, or - where the board was put in a mode of another size - is set at
the standard's timing for that size at 60 Hz, so the board stays in a
mode as its monitor goes. A DisplayPort socket with nothing on it has no
link to set: there the pipe goes on as it runs, and is set for the
monitor that comes. The others start dark, each naming the
monitor on its connector. Where the display reads a
program's buffers through the engine's page table (`RTGBF_DIRECT_FLIP`),
each of them takes the modes its monitor names on an HDMI or DVI link,
or the modes a DisplayPort sink names that a link to it carries - as
the lit board's connector does, below - and lights a pipe of its own
as it is first shown: one no other board's picture is on and no plane
reads, with the display's clocks raised for it beside what the other
pipes read. On DisplayPort the link is trained as it is lit, at the
smallest size that carries the mode, with 0.5 % down-spread as the
firmware's links have it. Its frames are the library's own, in the machine's memory
and read through the page table; another mode takes the pipe down and
lights it again, and the board lets it go as it goes. While no monitor
names a mode it has one of its own, 1920 x 1080 at 60 Hz, so it stays
in a mode as its monitor goes, its link lit as DVI; a monitor that
comes is handed the mode again, and where it takes HDMI the pipe is lit
again as HDMI, with its infoframe and its speakers. A DisplayPort
socket with no sink on it has no link to train: its board takes no
mode there and stays dark, and one lit stays lit as its sink goes.
Whenever a DisplayPort board is shown again in the mode it runs - as
the library shows a board whose monitor came back - the sink's lanes
are read, and where an awake sink has lost the link, as a monitor
plugged in again has, the link is trained anew at the size its
capabilities now give, the pipe running on, and the log says so; the
firmware's picture, before the board is first put in a mode, has no
clock to size a link by and is left as it runs. Its monitor is put
to sleep and woken as the lit board's is - a mode set meanwhile lights
the new pipe and puts it to sleep, without waking the monitor first -
its brightness is asked and set over DDC/CI, its colours go out in the
range asked for, and its monitor's speakers play as the lit board's do;
its pointer, overlay, film and mirror are the library's or none. Without
the page table the others stay dark, taking no mode and showing nothing.
On the lit board's connector, if it is HDMI, it takes every mode the
monitor names up to 340 MHz, plays the monitor's speakers, sends the
mode's infoframe, puts the monitor to sleep and sets its brightness over
DDC/CI; on a DVI connector the same up to 165 MHz, without sound or
infoframe. Each board's sound comes from an audio endpoint of its link's
own - the machine's audio driver lists one sink for each, `HDMI`, `HDMI
2` and so on, in the links' order - where the machine brings that one
out and no other board's link carries it, and else from the first that
none carries; its samples are counted out by a clock the whole display
has one of, which follows the first pipe whose link carries sound. On a
DisplayPort socket an adaptor for HDMI or DVI is plugged into, the link
through it is DVI, as on a DVI connector - no faster than the adaptor
takes, where it says it takes less - and the monitor behind it is read
over the DDC line. A DisplayPort monitor is named from its EDID, read
over the line's AUX channel after its receiver's capabilities - the
rate and lanes it takes - and on the board the firmware lit, as on a
board lit from cold, it takes every mode it names that a link to it
carries (below); it is not put to sleep and its brightness is not set.
A USB-C socket's DisplayPort, tunnelled
through the machine's USB4 controller, is not driven. What it does past
the firmware's mode stands on the device's own processors, each running
firmware from `DEVS:firmware/amdgpu/`, which `scripts/fetch-amdgpu.sh`
puts on the x86-64 disk: every other mode and the monitor's sleep need
the display controller's (`dcn_3_1_4_dmcub.bin`); the drawing on the
device's engines needs the security processor's table of contents
(`psp_13_0_4_toc.bin`) and the graphics block's eight files - its
command processor's three (`gc_11_0_1_pfp.bin`, `gc_11_0_1_me.bin`,
`gc_11_0_1_mec.bin`), its RLC's (`gc_11_0_1_rlc.bin`), its scheduler's
two pipes' (`gc_11_0_1_mes_2.bin`, `gc_11_0_1_mes1.bin`), its power
controller's (`gc_11_0_1_imu.bin`) and its DMA engine's
(`sdma_6_0_1.bin`); and the video decoder that films are decoded on
(video.resource) needs `vcn_4_0_2.bin`. A file that is missing costs
only what stands on it, and the log says so: without the controller's
the board keeps the firmware's mode and is blank instead of asleep, and
without the graphics block's every drawing is the cores'.

Each board has its connector - the lit board's the one whose PHY
drives the link the firmware lit - with its DDC and hot-plug lines
found through the BIOS's table of GPIO pins. Its `detect` reads whether the hot-plug line
senses a monitor and its EDID - on HDMI and DVI over the DDC line by
the display engine's I2C engine, on DisplayPort by I2C over the line's
AUX channel, 16 bytes at a time - so `C:Rtg` and
`GetBoardMonitor` name the monitor; a monitor plugged in or pulled out
raises the line's interrupt, which has the library look again, and a
monitor the line senses whose EDID does not answer yet is looked at
again a while later (`asked.again`). On
DisplayPort the socket's pins are sensed first: a DisplayPort sink
holds the DDC line's clock pin low, an adaptor for HDMI or DVI (dual
mode) pulls it up, and behind an adaptor the monitor is read over the
DDC line by the I2C engine, as on HDMI. A sink's capabilities are read
first, and the EDID only where they read: the repeaters' on the cable with the reply waited for
3.2 ms - where that does not go through, the sink woken by reading its
power state up to ten times, a millisecond apart - and repeaters found
put in transparent mode and told how many there are; then the
receiver's own, each try 30 ms after the last, 20 at the most. Each read of the
sink's registers is asked again until it is ACKed, 32 times at the
most, half a millisecond apart; each I2C packet seven times at the
least, more for a long one, and again for the bus's DEFERs. An AUX
engine whose done flag stays set after it is acknowledged sends
nothing: it is reset, and one still so ends the read at once
(`RTG_AMD_AUX_STUCK`).

The board starts the display controller as it is made, before the
library first looks at the monitor: its firmware
(`DEVS:firmware/amdgpu/dcn_3_1_4_dmcub.bin`, `scripts/fetch-amdgpu.sh`)
loaded by the device's security processor. Where it does not start -
the board made in a task, which reads no files, the firmware's files
missing, a controller that does not come up - the log says why and the
board makes one timing, the firmware's: of the timings the monitor
names, `check_mode` takes the one with the picture, line and frame the
pipe scans, and the board stays in it.

While the controller runs, `check_mode` takes every progressive timing
the monitor names whose picture fits the frames the board reads from,
up to 340 MHz on HDMI and 165 MHz on DVI, and a show in another mode
sets the pipe to it - where one of the power manager's states serves its
picture (below). The display's clocks are raised first where the new
mode's picture needs them faster, then the pipe is taken down as
`RTGCTRL_AMD_PIPE` takes it, its fetcher blanked, and brought up in the
new mode, and the clocks are lowered to what its picture needs once it
runs: the timing
generator's totals, blanking, syncs and global sync, the fetcher's
viewport and schedule, the scaler passing the picture through at its
own size, the output's size, and the pixel clock and the stream by the
video BIOS's tables. The link is HDMI where the monitor's EDID says it
takes HDMI - so its sound goes on in any mode - with the mode's AVI
infoframe sent each frame, DVI otherwise. On a DisplayPort monitor a
mode is taken where a link to it carries the mode's pixels at 24 bits
each: the largest link is the fastest rate and the most lanes the sink
names, at no faster a rate than the BIOS says the connector is wired
for (HBR3 where it says nothing), on no more lanes than the socket
leaves DisplayPort - two on a USB-C socket that USB shares - and
through repeaters on the cable no faster and on no more lanes than
they name, where their capabilities are of DPCD 1.4 or later (one that
takes a 128b/132b rate holds no 8b/10b rate back); within it the link is set at the
slowest rate that carries the mode, on the fewest lanes at that rate -
from one lane at RBR, the lanes doubled before the rate is raised - as
a slower link leaves the cable and the sink the most margin. The set
takes the link down with the pipe - the stream
blanked, the sink told to sleep and the PHY switched off, then the
timing generator stopped - and brings it up after it: the timing
generator's pixel clock the DP DTO's at the mode's clock, the sink told
the stream's attributes (MSA: the mode's totals, start, syncs and size,
8 bits a colour, RGB, the range) and the encoder set to pack the pixels
so, whatever depth the firmware sent them at, the link trained at its new size and
the stream sent. A link that does not train is sent the stream
nonetheless, and the set is said on the log with how its training went. The fetcher's schedule is
worked out for one plane of 32-bit pixels, unscaled, read at the
device's physical addresses at the clocks set: when in the blank it
starts, how many lines ahead it fetches, and how its requests are paced
in the hub's 24 MHz reference, with its time to urgency, which the
firmware leaves off, used from then on. A mode set is said on the log, with how long the pipe was down; the
frames keep their size and rows, so a mode larger than the firmware's
is not offered. The firmware's picture stays until the board is first
shown in another mode: the mode its settings' line names
(`Rtg amd.1 SET MODE=1920x1080@60 SAVE` for the NucBox's HDMI socket),
else the one the monitor prefers.

The display's clocks are the device's, set for what the pipes of every
board on it read: each board's picture's fetcher, counted in the frames'
rows whatever buffer it reads, and each plane lit beside it - the
overlay counted at its largest, so it moves with the clocks as they are,
a film by its scaling and taps - each at the timings of its board's
timing generator. For them the driver works out, as the vendor's model
of the engine's bandwidth does, the display clock - for the fastest
pixel clock - the pipes' clock and each pipe's share of it, the display
controller's clock in deep sleep, which moves every plane's bytes, and
the lowest of the power manager's states whose controller and fabric
clocks and memory return what the pipes read, the memory's kind and
channels as the video BIOS names them. The manager is asked for them
before a change where one goes up, and once the pipes have taken it
where one goes down; each pipe's divider of the pipes' clock is set in
the engine, and the display controller is told them. Each lit pipe's
schedule is worked out at them, the other pipes' anew where they change,
whichever board's they are, with each timing generator's global sync, at
one update of that generator, and the clocks go down once a frame of
each has passed. The hub's watermarks are worked out by the same model -
urgency, a trip to the memory, self-refresh's entry and exit, the memory
clock's change, the share of the return the planes read - and written
into all four of the hub's sets, which the manager picks between by the
controller's clock: before a change those that go up, once the pipes
have taken it every one, and then the memory is let into self-refresh
between the fetchers' bursts, which the firmware forbids. Every fetcher
the board gives a schedule reads with its time to urgency, which in the
blank starts from the longest of those watermarks the blank allows. A
mode, or a plane, no state serves is refused. The board's first show
sets the clocks and the watermarks for its picture, and the manager is
told the display is in use, so the engine's idle optimizations and its
deeper power states stay off while a monitor is driven. `C:test/Gpu
CLOCKS` prints what was asked beside what the manager answered and what
runs, and the hub's sets; `C:test/Gpu MODES` the clocks and the hub's
first set in each mode.

The link's sound is set each time the board is put in a mode: the
sample clock and the numbers the monitor rebuilds it from at the mode's
pixel clock, the channels the monitor's speakers take, and the codec's
endpoint told what the monitor plays as its EDID says - its channels,
rates and sample sizes of uncompressed sound, less the rates the mode's
blanking has no room for, its speakers, maker, product and name - which
the audio driver reads from the codec when a stream starts. A monitor
that plays no sound, and a link driven as DVI, carry none: the endpoint
says nothing is there, and the machine plays elsewhere.

The pointer is the pipe's own cursor on a board in `bgra32`: the
library's image copied into one of two images of the device's memory
and the cursor told to read it, its place and whether it is shown -
written with the output's cursor locked, so the pipe's next update takes
all of it or none. The pictures never hold it, and a move rewrites
nothing but the cursor's place. Partly off the picture's top left, the
cursor stays at its edge with its hot spot moved in by as much.
`C:test/Gpu POINTER` shows a still picture and prints its checksum with
the pointer hidden, at three places and hidden again, and what the
cursor is told at each.

The overlay is a plane of its own where the pointer is the cursor: a
free pipe of the engine lit on the picture's timing generator, reading
one of two images of the device's memory that take turns, and laid over
the picture by the blender with its pixels' alpha. Only the part of it
on the glass is fetched; with the picture mirrored the plane is
mirrored with it. The pointer is that pipe's cursor too, so it stays
above the overlay. The plane goes down for a mode set and while the
monitor sleeps, and is lit again after. The picture itself goes through
its scaler's bypass, a pixel where the fetcher read it, so a plane's
pixels and the picture's meet where they belong. `C:test/Gpu OVERLAY`
checks it: for each way of mirroring, an overlay at a place on the
picture, partly off its top left and partly off its bottom right, with
the pointer hidden, over it and across its edge - the program drawing
picture, overlay and pointer itself, against the board laying them; all
thirty-six are the same. Where a pointer's pixel is partly clear over a
clear pixel of the overlay, both pipes' cursors lay it, so it is
blended twice there.

Bands are read by the display too, up to four, one a pipe
(`direct_bands`): the first that shows anything by the picture's
fetcher, each after it by a plane of its own on a free pipe, laid whole by the blender
under the overlay's plane, each reading only its band's lines of its
buffer from the row its origin says - the buffer's pages mapped in the
engine's page table as a flipped buffer's are. A buffer narrower than
the mode by a whole number is scaled up by its plane's scaler, one tap
each way, every pixel shown as many times across and down, as the
library composes it; a buffer of a width that is no whole number of
the mode's, a repeating band, or more bands than pipes free are made in
a frame. Lines no band shows are the blender's background, black. The
pointer is laid by the pipe of each band it is over, in that band's
buffer - over a scaled band at the band's scale. Where the hub gives a
new plane no buffer, the bands are made in frames until the next mode
set, and the log says so. `C:test/Gpu BANDS` checks it: a picture pulled
down over another, one shown from part way down, three at once with
one at twice its size, one at four times from part way into its first
row, one whose rows end above its band's last line - for each way of
mirroring, the first with the pointer in each band and across their
edge, and the first and the third with the overlay across their edge as
well, the third then on all four pipes - each read as it is, against the
same bands made in a frame; on the NucBox all forty are the same, read
by as many fetchers as there are bands and planes, and again after the
monitor slept through two mode sets.

The picture is mirrored about either axis by the fetcher
(`RTGBC_MIRROR_X`, `RTGBC_MIRROR_Y`, `Rtg amd.0 SET MIRROR=X`): its
horizontal mirror for left to right, half a turn and the mirror for top
to bottom, half a turn for both - the frames and the firmware's
framebuffer alike, nothing composed again. The pointer turns with it:
the cursor's place goes with the fetcher's turn as a pixel of the
picture does, while its image is laid on the glass as it is, so on each
axis mirrored the image is copied reversed and the place is its far
edge. `C:test/Gpu MIRROR` checks it: for each way of mirroring, the
checksum of a picture the program mirrors itself with the pointer's
image drawn in, against the board mirroring the picture and laying its
cursor - with the pointer hidden, in the middle, and partly off each
corner; all sixteen are the same.

The colours go out in full or limited range (`RTGBC_COLOR_RANGE`,
`Rtg amd.0 SET RANGE=LIMITED`): the range the settings ask for, else
limited for a CEA mode to an HDMI monitor that does not let its range
be chosen, else full. The range is the blender's output matrix for the
pipe's output - the identity, or 0x1B67 of each colour with 0x201
added - set at each show, and said in the AVI infoframe, which is
written into the running link where it changed: in the firmware's mode
too, which sends no infoframe, so the monitor is told from the first
picture on. A change of range is said on the log; `C:test/Gpu RANGE`
shows a still picture and prints its checksum in full, limited and full
range. The link carries RGB at 8 bits a colour, the frames' own.

The monitor's brightness (`RTGBC_BRIGHTNESS`, `C:Backlight`) is its own,
asked for and set over DDC/CI on an HDMI or DVI connector, or behind an
adaptor on a DisplayPort socket, by the display engine's I2C engine, in
per cent of its largest; the log says the first time whether the monitor
answers, and again when that changes. A monitor without DDC/CI, or with
it switched off in its menu, answers nothing, and the library keeps what
was last heard or set.

Asleep (`RTGBC_POWER`, the Blanker's sleep), the monitor is sent
nothing, which it sleeps at: the pipe goes down in its mode as
`RTGCTRL_AMD_PIPE` takes it - an HDMI monitor muted, the timing
generator stopped, the link let go of, the PHY off and its PLL powered
down - and on waking comes up in that mode again, the pixel clock set
anew, the link's sound with it. The timing generator takes its pixel
clock from the PHY's PLL, so no frames are counted while asleep: the
library waits by the clock, and the frame last flipped to is read once
the pipe runs. A mode set while asleep wakes the pipe for the set and
puts it to sleep after. Each sleep and wake is said on the log, with how
long it took; `C:test/Gpu SLEEP n` puts the monitor to sleep for n
seconds and prints the picture's checksum and the pipe's frames before,
while asleep and after. Without the display controller the board is
blank instead of asleep.

**The engine on `amd`.** The lit board fills and copies on the graphics
block's DMA engine (`FillRect`, `CopyRect`, `CopyRects`), and lays,
scales and draws shapes and tiles with kernels of its own on the block's
compute engine (`BlendPixels`, `BlendRect`, `ScalePixels`,
`BlitTemplate`, `BlitPattern`), each pixel the one graphics.library
makes - the board carries the kernels, built with it by the build's
compiler. The board starts the block itself, beside the desktop, in a
process of its own begun as it is made: the block's firmware read from
`DEVS:firmware/amdgpu/`, the block started, its two engines' queues
running and the kernels loaded, in about 600 ms, more beside the
desktop's own start at boot; `RTGCTRL_SETTLED` answers once that has
ended, which `C:Rtg TRIED` waits for, and the log says how it went.
Until then, and where it failed, every job is the cores'. A job of the
kernels not done within a second has the compute engine's queue reset
(`ResetGPUCompute`): where the reset writes the job to the queue again
it runs again, and where the reset gives it up the board sends it again
at once - the library draws it only where that is given up too. A job
may have been drawn in part or whole by then, and a picture, a colour
or a scale laid twice would be wrong, so the kernels mark each wave of
32 threads that has laid its pixels, a byte each, and a wave whose mark
is set leaves its pixels as they are. The marks are in plain memory
mapped cached in the graphics block (`GPUMAP_CACHED`), where they take
the large jobs 1 to 5 per cent longer on the NucBox, against two to
three times as long uncached; a job too large for the board's pieces
of them, or one that finds them all taken, is the library's.
The reset lets the waves on the engine finish before it gives a job
up, so that each wave has laid its pixels and set its mark, or not
begun; with the waves reset at once instead, nine resets in the middle
of a job left 1009 pixels laid twice, a wave's at a time.
`C:test/Gpu KERNELS RESET` holds
the queue with spinning waves on one compute unit and on every one,
and has the board lay a picture, a colour and a scale behind them,
then resets the queue in the middle of each, 200 to 1000 us into it:
on the NucBox the reset gives up the job behind one unit's waves,
which had run beside them, and the board sends it again; the job
behind every unit's waves the reset writes again; a job reset in its
middle is given up with 6 to 61 per cent of its waves done, and the
board sends it again for the rest; every pixel is the library's single
job. Only waves still running after 100 ms - a kernel's that spins -
are reset then, by when the board's, of some microseconds each, have
finished; a job the library draws after its second give-up is laid
over what the kernels had laid. Where the queue cannot be reset, the
whole graphics block is (`GPURESET_BLOCK`): the board's job given up
with it is sent again once the block runs, and a copy or a fill of
the DMA engine's that it gives up is the library's.
`C:test/Gpu KERNELS RESET WHOLE` resets the block in the middle of
each job instead of the queue: on the NucBox the block runs again 65
to 74 ms on, each job is given up with 3 to 65 per cent of its waves
done and sent again for the rest, and every pixel is the library's
single job, on the device's memory, the machine's and through the
window. Where the block does not come back either, the kernels are not
used again. A fill or a
copy is the engine's where what it reads and writes is more than the
CPU's caches below the memory hold together, as the cores' cache leaves
give them - 24 MiB on the NucBox, where on its 2560x1440 desktop that is
a copy of a whole picture between two buffers; a picture or a colour
laid, a scale, and a shape or a tile in both colours are the kernels'
where they land on 65536 pixels or more, 256 x 256, below which a job of
theirs, some 90 us however small, takes longer than the cores need; a
shape or a tile in ink alone is never theirs, which the kernels draw no
sooner than the cores. The rest the cores do sooner, often many times
sooner, and it is refused. A job that reads a buffer of the device's
own memory - a copy from it, a picture, a colour or a scale laid over
it - is the engines' from fewer pixels, as the cores read that memory
uncached: where the machine has it a copy of more than 8 KiB of its
two rectangles, a picture over 64 x 64 pixels, a colour over 384 and a
scale onto 8192; through the memory window a copy of more than 512
bytes, a picture over 64 x 64, a colour over 64 pixels and a scale onto
4096. A fill there, which the cores write gathered, stays by the caches.
On the
NucBox a picture laid over 64 x 64 pixels of a frame takes the kernels
93 us and the cores 410, a copy of 64 x 64 from one the engine 100 and
the cores 241. `RTGCTRL_AMD_ENGINE` hands the engines every
job they can do, or none, for a program that times them against the
cores. The rows a job touches are mapped for it (`MapGPUMemory`), the
hub snooping the CPU's caches, so nothing is written back first; a
buffer of the device's own memory - the frames, the firmware's
framebuffer, a piece of `AllocGPUMemory`'s - is reached through the
hub's aperture with nothing mapped, the device's host data path flushed
first where the CPU writes it through the memory window. A fill
of whole rows is one constant fill, any other a copy from a row of the
colour; a copy is one sub-window copy each, and a scroll within one
buffer is cut into bands of rows, each clear of itself. A move along its
rows alone, which the engine would cut into columns that take it nearly
three times as long as rows, and a move of more than 256 bands are
refused; pixels are of one, two or four bytes, a buffer's start and its rows' length whole four bytes. A
kernel's job is one dispatch over the rectangle, a thread a pixel in
groups of 64, each group on a span of 64 pixels of the buffer's memory,
so that two groups of a row never write parts of one cache line.
Pictures are `bgra32` or `rgba32`, laid and scaled over `bgra32`; shapes
and tiles are drawn on two bytes a pixel or four; a picture or a shape
that shares memory with the rectangle, a scale in which one pixel would
be the mean of more than 4096 of the picture's, and sides of more than
65536 pixels are refused.
`C:test/Gpu BLITS` does 30 jobs on two buffers of 28 MiB handed to
the board, each against graphics.library's on plain memory: on the
NucBox every pixel is the same, a copy of 14 MiB between two buffers
takes the engine 890 us and the cores 1227, a fill of 28 MiB 1234 and
1289, a scroll by 16 rows 1689 and 1643. `C:test/Gpu KERNELS` draws 49
blends, colours, scales - laid by their coverage as `ScalePixelArray`
lays them, and stored as a smooth `BitMapScale` stores them
(`RTGPIXF_STORE`) - shapes and tiles through graphics.library into a
buffer of 28 MiB handed to the board and into one of plain memory, every
job given to the kernels and then by the board's own rule, each drawing
begun with nothing it touches in the CPU's caches: on the NucBox every
pixel is the same, a picture laid over 2560 x 2880 pixels takes the
kernels 2283 to 2331 us and the cores 2763 to 2906, over 1024 x 1024 450
to 463 and 559 to 561, a colour over 1024 x 1024 333 and 553 to 558, a
picture scaled up twice to the whole buffer 3408 to 3414 and 6951 to
7056, stored 3144 to 3145 and 6087 to 6119, from 128 to 256 pixels a
side 145 and 198, a shape in both colours over the whole buffer 1480 to
1487 and 1793 to 2047, a tile 1150 to 1168 and 1678 to 1915; over 64 x
64 a picture takes the kernels 88 to 100 us and the cores 14 to 19.
`DEVICE` and `WINDOW` hand the board pieces of `AllocGPUMemory`'s
instead, through the machine's place for them and through the memory
window: every pixel is the same there too, and the engines take as long
as on the machine's memory - a picture laid over 2560 x 2880 2288 and
2327 us, a copy of 14 MiB 860 - where the cores, which read the
device's memory uncached, take 72862 and 203781 us for the picture and
10551 and 41766 for the copy, and a fill, which they write gathered, 864
and 3036 against the engine's 1243 and 2388. There the board's rule
hands the engines the small jobs that read that memory as well, each
the quicker side's at every size tried and the cores' where the two take
as long, the colours and the copies tried on either side of where they
cross: a picture over 64 x 64
the kernels', 93 us against the cores' 410 through the machine's place,
over 32 x 32 the cores', 5; a colour over 16 x 24 the kernels' through
the machine's place, 70 to 91 us against 95, over 16 x 16 the cores', 63
to 65 against 77 to 91, and through the window over 8 x 8 the kernels',
64 to 91 against 82 to 104, over 8 x 4 the cores', 41 to 60 against 66
to 90; a copy of 40 x 32 the engine's through the machine's place, 84
to 91 us against the cores' 97 to 98, of 32 x 32 the cores', 89 against
88 to 89, and through the window of 8 x 12 the engine's, 93 to 102
against 134 to 141, of 8 x 8 the cores', 85 against 84 to 101.
Two things a program does not see move these timings. The data
fabric's clock (`GetGPUClock`), which the power manager moves between
500 and 1960 MHz, carries the cores' reads and writes of memory and the
engines' alike: through the memory window it stays at 500 MHz nearly
throughout, and the cores' fills and copies of plain memory and the
engines' of the device's memory then take two to three times as long
as at 1960 - a fill of 28 MiB of plain memory 2244 us against 764, the
engine's of the device's 2391 against 1234 - while the cores' own clock
holds at about 4.9 GHz. A job graphics.library shares between the cores
is done by its asker alone while another shared job is under way
(`ShareWork`), and a part whose worker's core a task of a higher
priority keeps busy - as `C:test/Gpu` keeps one without waiting - is
done by the job's asker once its own part is, so a job the desktop
shares beside Gpu holds the workers no longer than its asker takes for
those parts: in a pass of BLITS on the device's memory no job found
the workers taken, and each job's runs swung by 1.2 times at most.
`C:test/Gpu` runs each job three times and says the least and the most,
both clocks as each run started, and how many parts exec's workers took
just before the board's side.
The
block stays powered while the board runs, its clocks stopped while it is
idle - it is never let switch off, as on the NucBox it does not come
back - which costs the video decoder about a fifth of its speed after
its first run in a boot: a film of 502 frames the first run decodes in
248 ms takes every later one 300 to 303.

**Video layers.** On the VisionFive 2 the layer is the DC8200's first
overlay: NV12 and I420, BT.601 and BT.709, video's range and the whole
byte - by matrices worked out in the driver - pictures up to
4096 x 4096, three times up and a tenth down. Each plane's rows start on
16 bytes, below 4 GiB; a place partly off the display is cut to it, the
picture's left and top in whole runs of 32 pixels and pairs of rows. The
decoder's frames and videocodec's Motion JPEG frames are laid out for
it. The controller keys the shades of the key a window's shadow darkens
it to as well (layers' compose darkens by multiplying), so a shadow on
a film shows the film, undarkened, not a dark band.

On an AMD display (`amd`, the NucBox) the layer is a plane of the
display engine on a free pipe, lit on the picture's timing generator:
NV12 of eight bits, BT.601 and BT.709, video's range and the whole
byte, by the vendor's matrices; pictures up to 4096 x 4096, sixteen
times up and a sixth down, each way on its own, filtered with as many
of the vendor's taps as the scale takes, two to eight. Each plane's
rows are a whole number of 256 bytes and its start on two bytes - part
way into 256 is read as a viewport that starts there - and are read
through the engine's page table, as a flipped buffer is. The decoder's
frames start on 256 bytes; the frames decoded by the processor are
I420, which the engine does not read, and go through graphics. Under
the picture, the picture's own keyer makes the key and the shades a
shadow leaves of it clear - each channel's eight bits within their
bounds - and the picture is laid over the film by each pixel's alpha;
the pointer is laid over the film as over the picture. Over the
picture, the film covers it whole, the pointer too: a cursor is laid by
the picture's pipe, under the film. While a layer is open the bands
are made in frames. A frame shown on the layer and a flip of the
picture each wait for the update that takes them without holding up
the other: both are taken at the same update, so a film keeps its
pictures' times while the picture under it changes. The film goes down with the pipe for a mode set
and the monitor's sleep and is lit again after. `C:test/Gpu VIDEO`
checks it with a frame whose planes start part way into 256 bytes:
the frame's black, white, red, green and blue, each against the same
colour drawn; then the frame as it is - whole, off the glass's top left
and bottom right, a part of it, for each way of mirroring - moved while
shown, keyed over part of its place, under the key's shades and next
to colours near the key, with the pointer over it and across its edge,
after the monitor slept through two mode sets, made larger, smaller
and by 500 to 320, and over the picture with the pointer, each against
the same picture the program draws, and nothing shown, an empty place
and one off the glass against the picture with no layer; on the NucBox
all fifty-one are the same. The engine's arithmetic leaves the blue of
video's black, 16, a part of a step above nothing at the precision the
checksum reads; 15 and below are black in every channel.

On the VisionFive 2 `jh7110` says on the raw port when the power domain
or the transmitter's PLL does not come up, and when no monitor is
plugged in. `./zig build virt` starts QEMU without a display, so the
virt machine's ramfb is there only on a QEMU started with
`-device ramfb`; without it the machine has no display and runs on its
serial console.

## Tools

- `SYS:System/Displays` arranges and sets up the monitors in a window:
  every board with a monitor drawn to scale where it stands on the
  desk, numbered and named by its monitor; a display dragged and let go
  is put flush against the nearest, with their tops, middles or bottoms
  in line where they come near, and `Identify` shows each display's
  number on it for three seconds (`SetBoardOverlay`). Under the desk,
  the display picked: its mode - kept only when Keep is pressed within
  fifteen seconds, else put back -, whether it is the main display, its
  mirror, its brightness and its colour range. Each is in force at once,
  as a key of the board's settings line (`SetBoardSettings`); Save
  writes `display.prefs` for the running system and for the next start
  (`SaveBoardSettings`), Use for the running system alone, and Cancel
  puts every board's line back as it was when the window opened.
- `C:Rtg` lists the drivers, the devices - each with the driver that
  took it, and notes: lit by the firmware, the device a framebuffer lies
  behind, drivers from the disk off - and the boards, each with where
  its display stands on the desk the pointer goes across (intuition's
  `GetDeskPlace`; `-` off the desk); `Rtg fw.0` prints that board in
  full - its device, its state and what it can do, its place on the
  desk, its modes, its display memory cut into buffers, and how the
  stream is doing. `DRIVERS`, `DEVICES` and `BOARDS` print one list, `MODES`,
  `MEMORY` and `STATS` one section, `FULL` everything. `SET` changes a
  board's settings line key by key
  (`Rtg amd.0 SET MODE=1920x1080@60 FIRST=YES`, `Rtg amd.2 SET
  PLACE=0,1440` for a monitor below a 2560x1440 one, `PLACE=NONE` to
  have it beside the others again; `CLEAR` takes the line away first)
  or a device's driver
  (`Rtg SET DEVICE=pci.01:00.0 DRIVER=OFF`), and `SAVE` writes
  `display.prefs` for the running system and for the next start. A
  line's keys are in force at once: a new mode puts the display in it,
  every screen there made again in its size. `RETRY` loads the drivers of `DEVS:gfxdrv/` again, those that did not
  come back the last time among them; `TRIED` says the drivers that
  were loaded came back.
- `C:BindDrivers` has rtg.library load the display drivers on the disk
  that this machine has a display for (`LoadRtgDrivers`), before it
  starts the block devices.
- `C:SetPrefs` hands `ENV:Sys/display.prefs` to rtg.library with the
  system's other settings files, at boot; `SetPrefs SHOW` prints a
  `DISPLAY` line for each board.
- `C:Backlight` reads and sets the brightness of the machine's display
  through rtg.library; on a board with an IO expander it reads the
  expander's pins and its analogue input too (expander.resource).
- `C:test/Engine` checks the board's FillRect and CopyRect pixel for
  pixel against the CPU - rectangles that start and end anywhere in a
  cache line, copies between buffers, within one and out of plain
  memory - and its blends and scales against graphics.library's own
  software, times both, and counts the frames the display starved of
  meanwhile. `LOAD n` fills a whole buffer n times, by the board and by
  the CPU, and `DRAG n` moves an overlay of 128 x 128 with the pointer n
  steps, as an icon is dragged; each prints the starved frames before
  and after.
- `C:test/Bands` shows three buffers in bands, one of them scaled, and
  draws into one while it is shown.
- `C:test/Capture` reads the display back (`OpenDisplayCapture`) `TIMES`
  times, `DELAY` ticks apart, and prints the rectangles that changed each
  time and how long the read took; `TO` writes the picture as a PPM file,
  `SUMS` prints a sum of it for each band of so many rows, to compare
  with a picture taken outside the machine, `POINTER` lays the pointer
  into it.
- `C:test/Screens` double-buffers a screen and prints the frame rate;
  `SWITCH` puts two screens on the display to drag and switch; `MOVE`
  pulls a second screen half way down and back, which shows the bands;
  `BOARD=` opens them on the board it names.
- `C:test/Speed2D` times how long the display takes to be drawn over
  whole - a fill, a colour laid over at half strength, a picture laid
  over by its coverage, one scaled up twice, a window's worth moved, a
  pattern and a template - and checks that each was drawn right.
