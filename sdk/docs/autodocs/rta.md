# rta.library

rta.library's functions: the sound outputs and inputs of this machine
and the drivers that drive them. A driver registers itself and makes a
sink for each output it finds, and a source for each way in; a sink
has modes and, once started, a ring of buffers the caller fills one at
a time as each is played, a source a ring the caller takes one at a
time as each is filled. A part fed over I2S is a sink on a transport,
the line, and one read over it a source on the same. audio.device is
what plays through a sink and records from a source. Open it with
OpenLibrary("rta.library", 1).

Generated from the source by `./zig build autodoc`.

## Index

- [AddRtaDriver](#addrtadriver) - Puts a driver on the library's list.
- [AudioTransportBuffer](#audiotransportbuffer) - The next buffer of a running line to fill.
- [AudioTransportInput](#audiotransportinput) - The buffer a running way in has just filled.
- [CreateAudioTransportTagList](#createaudiotransporttaglist) - Makes a line from a driver, for a sink to play through.
- [CreateSinkTagList](#createsinktaglist) - Makes a sink from a driver.
- [CreateSourceTagList](#createsourcetaglist) - Makes a source from a driver.
- [DeleteAudioTransport](#deleteaudiotransport) - Gives a line back.
- [DeleteSink](#deletesink) - Gives a sink back.
- [DeleteSource](#deletesource) - Gives a source back.
- [FindRtaDriver](#findrtadriver) - Finds a driver by its name.
- [FindSink](#findsink) - Finds a sink by its name.
- [FindSinkMode](#findsinkmode) - Finds a sink's mode by its rate and sides.
- [LockRtaDrivers](#lockrtadrivers) - Holds the driver list still.
- [NextRtaDriver](#nextrtadriver) - Walks the driver list.
- [NextSink](#nextsink) - Walks the list of sinks.
- [NextSinkMode](#nextsinkmode) - Walks a sink's modes.
- [NextSource](#nextsource) - Walks the list of sources.
- [NextSourceMode](#nextsourcemode) - Walks a source's modes.
- [PlayAudioTransportBuffer](#playaudiotransportbuffer) - Hands a filled buffer to the line.
- [PlaySinkBuffer](#playsinkbuffer) - Hands a filled buffer on to the output.
- [RemRtaDriver](#remrtadriver) - Takes a driver off the library's list.
- [RtaErrorText](#rtaerrortext) - An error code in words.
- [RtaLastError](#rtalasterror) - Why the last create failed.
- [SetSinkMode](#setsinkmode) - Puts a sink in a mode.
- [SetSourcePlugged](#setsourceplugged) - Says whether something is plugged into the jack a source is on.
- [SetSourcePri](#setsourcepri) - Gives a source another priority, and with it another place on the list.
- [SinkBuffer](#sinkbuffer) - The next buffer of a running sink to fill.
- [SinkControl](#sinkcontrol) - Asks a sink's driver for something: one of the codes every sink reads alike, or one of its own.
- [SinkMode](#sinkmode) - The mode a sink is in.
- [SourceBuffer](#sourcebuffer) - The next buffer a running source has filled.
- [StartAudioTransport](#startaudiotransport) - Starts a line for a sink.
- [StartAudioTransportInput](#startaudiotransportinput) - Starts a line's way in for a source.
- [StartSink](#startsink) - Brings an output up and starts the ring it runs on.
- [StartSource](#startsource) - Brings a way in up and starts the ring it runs on.
- [StopAudioTransport](#stopaudiotransport) - Stops a line.
- [StopAudioTransportInput](#stopaudiotransportinput) - Stops a line's way in.
- [StopSink](#stopsink) - Stops an output.
- [StopSource](#stopsource) - Stops a way in.
- [UnlockRtaDrivers](#unlockrtadrivers) - Lets the driver list go.

## AddRtaDriver

Puts a driver on the library's list.

**SYNOPSIS**

```zig
fn AddRtaDriver(rb: *RtaBase, driver: *rta.RtaDriver) bool
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `driver` - the driver, with its name in `node.name`, what it makes in
  `type` and its operations in `ops`. On no list yet.

**RESULT**

True if it went on. False for a driver with no name, no operations, or
operations that fill in none of `create_sink`, `create_transport` and
`create_source`, and for a name already on the list.

**BEHAVIOR**

The list is kept by priority, so a caller walking it meets the most
wanted driver first. A driver that can make no sink, no line and no
source would sit on the list answering nothing, so it is refused.

**CONTEXT**

- Waits: yes, while another task holds the driver list.
- Interrupts: no. It may wait.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

The driver stays its own module's. The list holds it until
`RemRtaDriver`.

**BUGS**

None known.

**SEE ALSO**

`RemRtaDriver`, `FindRtaDriver`, `CreateSinkTagList`

**EXAMPLES**

```zig
if (!rb.AddRtaDriver(&state.driver)) return error.DriverRefused;
```

## AudioTransportBuffer

The next buffer of a running line to fill.

**SYNOPSIS**

```zig
fn AudioTransportBuffer(rb: *RtaBase, io: *rta.AudioTransport) ?[*]i16
```

**SINCE**

1.0. LVO -100.

**INPUTS**

- `io` - a started line.

**RESULT**

A buffer the line has played and not yet come back to,
`buffer_frames` stereo frames of 16-bit samples, or null when the
caller has had every one played since, or the line is not started.

**BEHAVIOR**

As `SinkBuffer`, for a sink's driver: called until null, the oldest
first - or the one played last, where the line keeps no more - and the
buffers played again because the caller came late are counted in the
line's `underruns`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The buffer is the caller's to write until `PlayAudioTransportBuffer`.

**BUGS**

None known.

**SEE ALSO**

`PlayAudioTransportBuffer`, `SinkBuffer`

**EXAMPLES**

```zig
const frames = rb.AudioTransportBuffer(io) orelse return null;
```

## AudioTransportInput

The buffer a running way in has just filled.

**SYNOPSIS**

```zig
fn AudioTransportInput(rb: *RtaBase, io: *rta.AudioTransport) ?[*]const i16
```

**SINCE**

1.3. LVO -164.

**INPUTS**

- `io` - a line whose way in is started.

**RESULT**

A buffer the way in has filled whole, `buffer_frames` stereo frames
of 16-bit samples, or null when the caller has had every one filled
since, or the way in is not started.

**BEHAVIOR**

As `SourceBuffer`, for a source's driver: called until null, the
oldest first - or the one filled last, where the line keeps no more -
and the buffers lost because the caller came late are counted in the
line's `overruns`. Where the data
cache covers the ring, the buffer comes back read from memory.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The buffer is the line's memory, the caller's to read until the ring
comes round to it.

**BUGS**

None known.

**SEE ALSO**

`StartAudioTransportInput`, `SourceBuffer`

**EXAMPLES**

```zig
const frames = rb.AudioTransportInput(io) orelse return null;
```

## CreateAudioTransportTagList

Makes a line from a driver, for a sink to play through.

**SYNOPSIS**

```zig
fn CreateAudioTransportTagList(rb: *RtaBase, driver_name: [*:0]const u8, tag_list: ?[*]const TagItem) ?*rta.AudioTransport
```

**SINCE**

1.0. LVO -84.

**INPUTS**

- `driver_name` - the driver to make it with ("i2s").
- `tag_list` - the `RTAA_` options - its name, data for the caller,
  `RTAA_ErrorPtr` for the reason if it fails - and the part's `PART_`
  tags, whose pads the line drives.

**RESULT**

The line, or null. `RtaLastError` - and `RTAA_ErrorPtr`, if given -
then says why: `RTAERR_NO_DRIVER`, `RTAERR_NO_MEMORY`, or what the
driver answered - `RTAERR_BAD_TAGS` for a part whose lines are not
pads of the chip.

**BEHAVIOR**

A part fed over I2S is two drivers: one for the line and one for the
part, whose sink names the line with `RTAA_Transport` when it is made.
Nothing is touched until the sink starts it.

**CONTEXT**

- Waits: yes, while another task holds the sink list, and if the
  driver does.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The caller's until `DeleteAudioTransport`. The driver is held
meanwhile.

**BUGS**

None known.

**SEE ALSO**

`DeleteAudioTransport`, `CreateSinkTagList`, `StartAudioTransport`

**EXAMPLES**

```zig
const io = rb.CreateAudioTransportTagList("i2s", part.tags) orelse return;
```

## CreateSinkTagList

Makes a sink from a driver.

**SYNOPSIS**

```zig
fn CreateSinkTagList(rb: *RtaBase, driver_name: [*:0]const u8, tag_list: ?[*]const TagItem) ?*rta.AudioSink
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `driver_name` - the driver to make it with.
- `tag_list` - the `RTAA_` options - the sink's name, its priority, the
  line its part is fed over, data for the caller, and `RTAA_ErrorPtr`
  for the reason if it fails - and the part's own `PART_` tags, which
  the driver reads.

**RESULT**

The sink, or null. `RtaLastError` - and `RTAA_ErrorPtr`, if given -
then says why: `RTAERR_NO_DRIVER`, `RTAERR_NO_MEMORY`,
`RTAERR_BAD_MODE` for a driver that gave it no mode, or what the
driver answered.

**BEHAVIOR**

The sink's handle and the driver's instance come from memory the
driver can read from its interrupts when it asks for that. The driver
fills the handle in: its operations, its modes and the ring it runs
on. The sink comes up in the mode its driver marked the default and is
not started; nothing of the part is touched until `StartSink`. It goes
on the list by `RTAA_Priority`, so the first on the list is the output
most wanted. Without `RTAA_Name` it is named after the driver and a
number: null0. Since 1.1 it has a number (`AudioSink.id`) worked out
from its driver's name and its own: the same output has the same one
from one boot to the next, and no two sinks on the list share one.

**CONTEXT**

- Waits: yes, while another task holds the sink list, and if the
  driver does.
- Interrupts: no.
- Locks: no spinlock may be held: a driver may wait.
- Process: a Task will do.

**OWNERSHIP**

The sink is the caller's until `DeleteSink`. The driver and a line it
names are held meanwhile.

**BUGS**

None known.

**SEE ALSO**

`DeleteSink`, `StartSink`, `NextSink`

**EXAMPLES**

```zig
const named = [_]TagItem{ .{ .tag = rta.tags.RTAA_Priority, .data = @bitCast(@as(isize, -100)) }, .{} };
const sink = rb.CreateSinkTagList("null", &named) orelse return null;
```

## CreateSourceTagList

Makes a source from a driver.

**SYNOPSIS**

```zig
fn CreateSourceTagList(rb: *RtaBase, driver_name: [*:0]const u8, tag_list: ?[*]const TagItem) ?*rta.AudioSource
```

**SINCE**

1.3. LVO -128.

**INPUTS**

- `driver_name` - the driver to make it with.
- `tag_list` - the `RTAA_` options - the source's name, its priority,
  the line its part is read over, data for the caller, and
  `RTAA_ErrorPtr` for the reason if it fails - and the part's own
  `PART_` tags, which the driver reads.

**RESULT**

The source, or null. `RtaLastError` - and `RTAA_ErrorPtr`, if given -
then says why: `RTAERR_NO_DRIVER`, `RTAERR_NO_MEMORY`,
`RTAERR_BAD_MODE` for a driver that gave it no mode, or what the
driver answered.

**BEHAVIOR**

As `CreateSinkTagList`, for a way in: the driver fills the handle in -
its operations, its modes and the ring it runs on - and nothing of the
part is touched until `StartSource`. Its `mode` is the one its driver
marked the default. It goes on the list of sources by `RTAA_Priority`,
so the first is the way in most wanted. Without `RTAA_Name` it is
named after the driver and a number. Its number (`AudioSource.id`) is
worked out from its driver's name and its own, the same from one boot
to the next, and no two sources share one.

**CONTEXT**

- Waits: yes, while another task holds the list, and if the driver
  does.
- Interrupts: no.
- Locks: no spinlock may be held: a driver may wait.
- Process: a Task will do.

**OWNERSHIP**

The source is the caller's until `DeleteSource`. The driver and a line
it names are held meanwhile.

**BUGS**

None known.

**SEE ALSO**

`DeleteSource`, `StartSource`, `NextSource`, `CreateSinkTagList`

**EXAMPLES**

```zig
const on_line = [_]TagItem{ .{ .tag = rta.tags.RTAA_Transport, .data = @intFromPtr(io) }, .{} };
const source = rb.CreateSourceTagList("es8311", &on_line) orelse return;
```

## DeleteAudioTransport

Gives a line back.

**SYNOPSIS**

```zig
fn DeleteAudioTransport(rb: *RtaBase, io: ?*rta.AudioTransport) void
```

**SINCE**

1.0. LVO -88.

**INPUTS**

- `io` - the line. Null does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

A line a sink or a source is still given, or one that is started either
way, is refused, with
`RTAERR_IN_USE` in `RtaLastError`. Otherwise the driver's `destroy` is
called and the line leaves the list.

**CONTEXT**

- Waits: yes, while another task holds the sink list, and if the
  driver does.
- Interrupts: no.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

The line is gone; its driver is one handle less.

**BUGS**

None known.

**SEE ALSO**

`CreateAudioTransportTagList`, `DeleteSink`

**EXAMPLES**

```zig
rb.DeleteSink(sink);
rb.DeleteAudioTransport(io);
```

## DeleteSink

Gives a sink back.

**SYNOPSIS**

```zig
fn DeleteSink(rb: *RtaBase, sink: ?*rta.AudioSink) void
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `sink` - the sink. Null does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

The sink leaves the list, the driver's `destroy` is called, and the
sink is freed. Since 1.4, one that is started - something plays
through it - leaves the list at once and is marked `AUDIOSF_GONE`, and
the task that started it is signalled with the signal it gave
`StartSink`; the rest happens when that task stops it (`StopSink`).
Until then the driver's operations are still called.

**CONTEXT**

- Waits: yes, while another task holds the sink list, and if the
  driver does.
- Interrupts: no.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

The sink is the caller's no more: it may not be used after, though
one that was started stays allocated until it is stopped. Its driver,
and the line it named, are one handle less once it is freed.

**BUGS**

None known.

**SEE ALSO**

`CreateSinkTagList`, `StopSink`

**EXAMPLES**

```zig
rb.DeleteSink(sink);
```

## DeleteSource

Gives a source back.

**SYNOPSIS**

```zig
fn DeleteSource(rb: *RtaBase, source: ?*rta.AudioSource) void
```

**SINCE**

1.3. LVO -132.

**INPUTS**

- `source` - the source. Null does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

The source leaves the list, the driver's `destroy` is called, and the
source is freed. Since 1.6, one that is started - something records
from it - leaves the list at once and is marked `AUDIOSRCF_GONE`, and
the task that started it is signalled with the signal it gave
`StartSource`; the rest happens when that task stops it
(`StopSource`). Until then the driver's operations are still called.
Before 1.6 a started source was refused, `RTAERR_IN_USE`.

**CONTEXT**

- Waits: yes, while another task holds the list, and if the driver
  does.
- Interrupts: no.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

The source is the caller's no more: it may not be used after, though
one that was started stays allocated until it is stopped. Its driver,
and the line it named, are one handle less once it is freed.

**BUGS**

None known.

**SEE ALSO**

`CreateSourceTagList`, `StopSource`

**EXAMPLES**

```zig
rb.DeleteSource(source);
```

## FindRtaDriver

Finds a driver by its name.

**SYNOPSIS**

```zig
fn FindRtaDriver(rb: *RtaBase, driver_name: [*:0]const u8) ?*rta.RtaDriver
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `driver_name` - the name it registered under ("es8311").

**RESULT**

The driver, or null if none of that name is on the list.

**BEHAVIOR**

The names are compared exactly, case and all.

**CONTEXT**

- Waits: yes, while another task holds the driver list.
- Interrupts: no.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

The driver is its module's. It may come off the list once the call has
let the list go; hold it with `LockRtaDrivers` to use the answer.

**BUGS**

None known.

**SEE ALSO**

`LockRtaDrivers`, `NextRtaDriver`

**EXAMPLES**

```zig
rb.LockRtaDrivers();
defer rb.UnlockRtaDrivers();
const driver = rb.FindRtaDriver("i2s") orelse return null;
```

## FindSink

Finds a sink by its name.

**SYNOPSIS**

```zig
fn FindSink(rb: *RtaBase, sink_name: [*:0]const u8) ?*rta.AudioSink
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `sink_name` - its name ("es8311", "null").

**RESULT**

The sink, or null if none of that name is alive.

**BEHAVIOR**

The names are compared exactly; the first of the name on the list is
the answer.

**CONTEXT**

- Waits: yes, while another task is changing the sink list.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The sink is whoever made it's.

**BUGS**

None known.

**SEE ALSO**

`NextSink`

**EXAMPLES**

```zig
const sink = rb.FindSink("null") orelse return null;
```

## FindSinkMode

Finds a sink's mode by its rate and sides.

**SYNOPSIS**

```zig
fn FindSinkMode(rb: *RtaBase, sink: *rta.AudioSink, rate: u32, channels: u32) ?*rta.AudioMode
```

**SINCE**

1.2. LVO -120.

**INPUTS**

- `sink` - the sink.
- `rate` - the frames a second wanted, or 0 for any.
- `channels` - the sides wanted, 1 or 2, or 0 for any.

**RESULT**

The first mode that matches, or null. With both 0, the sink's default
mode - the one marked `AUDIOMF_DEFAULT`, or else its first.

**BEHAVIOR**

Each 0 matches anything, so a caller can ask whether a sink runs at
44100 Hz at all, or for its default.

**CONTEXT**

- Waits: no.
- Interrupts: no. It calls through the jump table.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`NextSinkMode`, `SetSinkMode`

**EXAMPLES**

```zig
const cd = rb.FindSinkMode(sink, 44_100, 0) orelse rb.FindSinkMode(sink, 0, 0).?;
```

## LockRtaDrivers

Holds the driver list still.

**SYNOPSIS**

```zig
fn LockRtaDrivers(rb: *RtaBase) void
```

**SINCE**

1.0. LVO -32.

**INPUTS**

None.

**RESULT**

None.

**BEHAVIOR**

No driver goes on or comes off the list until `UnlockRtaDrivers`. It
nests: the same task may lock again, and unlocks as often.

**CONTEXT**

- Waits: yes, while another task holds the list.
- Interrupts: no.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

The caller holds the list until it unlocks it.

**BUGS**

None known.

**SEE ALSO**

`UnlockRtaDrivers`, `NextRtaDriver`

**EXAMPLES**

```zig
rb.LockRtaDrivers();
defer rb.UnlockRtaDrivers();
```

## NextRtaDriver

Walks the driver list.

**SYNOPSIS**

```zig
fn NextRtaDriver(rb: *RtaBase, after: ?*rta.RtaDriver) ?*rta.RtaDriver
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `after` - the driver to go on from, or null for the first.

**RESULT**

The next driver, or null at the end.

**BEHAVIOR**

The drivers by priority, highest first.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the caller holds the list with `LockRtaDrivers`.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`LockRtaDrivers`, `FindRtaDriver`

**EXAMPLES**

```zig
rb.LockRtaDrivers();
defer rb.UnlockRtaDrivers();
var driver = rb.NextRtaDriver(null);
while (driver) |d| : (driver = rb.NextRtaDriver(d)) list(d);
```

## NextSink

Walks the list of sinks.

**SYNOPSIS**

```zig
fn NextSink(rb: *RtaBase, after: ?*rta.AudioSink) ?*rta.AudioSink
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `after` - the sink to go on from, or null for the first.

**RESULT**

The next sink, or null at the end.

**BEHAVIOR**

The sinks alive by their priority, highest first: the first is the
output most wanted, the one audio.device plays through.

**CONTEXT**

- Waits: yes, while another task is changing the sink list.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The list is held for each step, not between
them: `after` must still be a sink, which the caller agrees on with
any task that may delete one.

**BUGS**

None known.

**SEE ALSO**

`FindSink`, `CreateSinkTagList`

**EXAMPLES**

```zig
var sink = rb.NextSink(null);
while (sink) |s| : (sink = rb.NextSink(s)) list(s);
```

## NextSinkMode

Walks a sink's modes.

**SYNOPSIS**

```zig
fn NextSinkMode(_: *RtaBase, sink: *rta.AudioSink, after: ?*rta.AudioMode) ?*rta.AudioMode
```

**SINCE**

1.2. LVO -116.

**INPUTS**

- `sink` - the sink.
- `after` - the mode to go on from, or null for the first.

**RESULT**

The next mode, or null at the end.

**BEHAVIOR**

The modes are the driver's, fixed when the sink was made, in the order
it gave them.

**CONTEXT**

- Waits: no.
- Interrupts: safe: the modes do not change after the sink is made.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The modes are the sink's.

**BUGS**

None known.

**SEE ALSO**

`FindSinkMode`, `SetSinkMode`, `SinkMode`

**EXAMPLES**

```zig
var mode = rb.NextSinkMode(sink, null);
while (mode) |m| : (mode = rb.NextSinkMode(sink, m)) list(m);
```

## NextSource

Walks the list of sources.

**SYNOPSIS**

```zig
fn NextSource(rb: *RtaBase, after: ?*rta.AudioSource) ?*rta.AudioSource
```

**SINCE**

1.3. LVO -136.

**INPUTS**

- `after` - the source to go on from, or null for the first.

**RESULT**

The next source, or null at the end.

**BEHAVIOR**

The sources alive by their priority, highest first: the first is the
way in most wanted, the one audio.device records from.

**CONTEXT**

- Waits: yes, while another task is changing the list.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The list is held for each step, not between
them: `after` must still be a source, which the caller agrees on with
any task that may delete one.

**BUGS**

None known.

**SEE ALSO**

`CreateSourceTagList`, `NextSink`

**EXAMPLES**

```zig
var source = rb.NextSource(null);
while (source) |s| : (source = rb.NextSource(s)) list(s);
```

## NextSourceMode

Walks a source's modes.

**SYNOPSIS**

```zig
fn NextSourceMode(_: *RtaBase, source: *rta.AudioSource, after: ?*rta.AudioMode) ?*rta.AudioMode
```

**SINCE**

1.3. LVO -140.

**INPUTS**

- `source` - the source.
- `after` - the mode to go on from, or null for the first.

**RESULT**

The next mode, or null at the end.

**BEHAVIOR**

The modes are the driver's, fixed when the source was made, in the
order it gave them.

**CONTEXT**

- Waits: no.
- Interrupts: safe: the modes do not change after the source is made.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. The modes are the source's.

**BUGS**

None known.

**SEE ALSO**

`StartSource`, `NextSinkMode`

**EXAMPLES**

```zig
var mode = rb.NextSourceMode(source, null);
while (mode) |m| : (mode = rb.NextSourceMode(source, m)) {
    if (m.rate == wanted) break;
}
```

## PlayAudioTransportBuffer

Hands a filled buffer to the line.

**SYNOPSIS**

```zig
fn PlayAudioTransportBuffer(rb: *RtaBase, io: *rta.AudioTransport, buffer: [*]i16) i32
```

**SINCE**

1.0. LVO -104.

**INPUTS**

- `io` - a started line.
- `buffer` - what `AudioTransportBuffer` gave, filled.

**RESULT**

`RTAERR_OK`, or `RTAERR_NOT_RUNNING` for a line that is not started.

**BEHAVIOR**

The buffer is written back out of the cache, where the DMA reads it
from, and played when the ring comes round to it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The buffer is the line's again.

**BUGS**

None known.

**SEE ALSO**

`AudioTransportBuffer`, `PlaySinkBuffer`

**EXAMPLES**

```zig
return rb.PlayAudioTransportBuffer(io, frames);
```

## PlaySinkBuffer

Hands a filled buffer on to the output.

**SYNOPSIS**

```zig
fn PlaySinkBuffer(rb: *RtaBase, sink: *rta.AudioSink, buffer: [*]i16) i32
```

**SINCE**

1.0. LVO -76.

**INPUTS**

- `sink` - a started sink.
- `buffer` - what `SinkBuffer` gave, filled.

**RESULT**

`RTAERR_OK`; `RTAERR_NOT_RUNNING` for a sink that is not started;
`RTAERR_NOT_SUPPORTED` for one whose driver takes no buffers.

**BEHAVIOR**

The driver makes the buffer the part's to read: written back out of
the cache where the DMA reads round it, converted where the part
wants another width, sent where the output is somewhere else. It is
heard once the ring comes round to it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do: the one that started the sink.

**OWNERSHIP**

The buffer is the sink's again.

**BUGS**

None known.

**SEE ALSO**

`SinkBuffer`

**EXAMPLES**

```zig
_ = rb.PlaySinkBuffer(sink, frames);
```

## RemRtaDriver

Takes a driver off the library's list.

**SYNOPSIS**

```zig
fn RemRtaDriver(rb: *RtaBase, driver: *rta.RtaDriver) bool
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `driver` - a driver `AddRtaDriver` took.

**RESULT**

True if it came off. False while a sink, a source or a line it made is
still alive, and for a driver that is not on the list.

**BEHAVIOR**

A driver whose handles are alive is still running code for them, so it
stays until the last of them has been deleted.

**CONTEXT**

- Waits: yes, while another task holds the driver list.
- Interrupts: no. It may wait.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

The driver is its module's again, to free or keep.

**BUGS**

None known.

**SEE ALSO**

`AddRtaDriver`, `DeleteSink`, `DeleteSource`, `DeleteAudioTransport`

**EXAMPLES**

```zig
if (!rb.RemRtaDriver(&state.driver)) return false; // still in use
```

## RtaErrorText

An error code in words.

**SYNOPSIS**

```zig
fn RtaErrorText(rb: *RtaBase, error_code: i32) [*:0]const u8
```

**SINCE**

1.0. LVO -112.

**INPUTS**

- `error_code` - an `RTAERR_` code.

**RESULT**

A short sentence, lower case, with no full stop: "unknown error" for a
code the library does not have.

**BEHAVIOR**

A constant string for each code.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The string is the library's, never freed.

**BUGS**

None known.

**SEE ALSO**

`RtaLastError`

**EXAMPLES**

```zig
io.printf("no output: %s\n", .{rb.RtaErrorText(code)});
```

## RtaLastError

Why the last create failed.

**SYNOPSIS**

```zig
fn RtaLastError(rb: *RtaBase) i32
```

**SINCE**

1.0. LVO -108.

**INPUTS**

None.

**RESULT**

The `RTAERR_` code the last call that answers with a pointer left, or
that `DeleteSink` or `DeleteAudioTransport` left when it refused.
`RTAERR_OK` after one that worked.

**BEHAVIOR**

It is one word for the whole library, not one per task.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing.

**NOTES**

A caller that cannot be sure it was the last to fail passes
`RTAA_ErrorPtr` and reads its own.

**BUGS**

None known.

**SEE ALSO**

`RtaErrorText`, `CreateSinkTagList`

**EXAMPLES**

```zig
const sink = rb.CreateSinkTagList("es8311", tags) orelse return rb.RtaLastError();
```

## SetSinkMode

Puts a sink in a mode.

**SYNOPSIS**

```zig
fn SetSinkMode(rb: *RtaBase, sink: *rta.AudioSink, mode: ?*rta.AudioMode) i32
```

**SINCE**

1.2. LVO -124.

**INPUTS**

- `sink` - the sink.
- `mode` - one of its modes, or null for its default.

**RESULT**

`RTAERR_OK`, or: `RTAERR_IN_USE` while the sink is started,
`RTAERR_BAD_MODE` for a mode that is not the sink's.

**BEHAVIOR**

The mode is the one the sink starts in from now on: `StartSink` hands
it to the driver, which clocks its part for it, and `SinkMode` answers
it. A started sink keeps the mode it runs in; a caller that wants
another stops it, sets the mode and starts it again.

**CONTEXT**

- Waits: no.
- Interrupts: no. It calls through the jump table.
- Locks: none needed: one task plays through a sink.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**BUGS**

None known.

**SEE ALSO**

`FindSinkMode`, `SinkMode`, `StartSink`

**EXAMPLES**

```zig
rb.StopSink(sink);
_ = rb.SetSinkMode(sink, rb.FindSinkMode(sink, 44_100, 0));
_ = rb.StartSink(sink, task, mask);
```

## SetSourcePlugged

Says whether something is plugged into the jack a source is on.

**SYNOPSIS**

```zig
fn SetSourcePlugged(rb: *RtaBase, source: *rta.AudioSource, plugged: bool) bool
```

**SINCE**

1.7. LVO -172.

**INPUTS**

- `source` - the source.
- `plugged` - whether something is plugged in.

**RESULT**

Whether something was plugged in before: `AUDIOSRCF_UNPLUGGED` was
clear.

**BEHAVIOR**

`AUDIOSRCF_UNPLUGGED` is cleared for `plugged` and set for its
opposite, the rest of the flags left as they are. A source starts
plugged in - a part with no jack, a microphone built into the
machine, a USB microphone, always is - and its driver says otherwise
where its part can tell. Nothing else changes: a source with nothing
plugged in can still be started, and records silence; where it stands
on the list is its priority's (`SetSourcePri`).

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: any.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. `source` must still be one, as for
`SetSourcePri`.

**BUGS**

None known.

**SEE ALSO**

`SetSourcePri`, `NextSource`

**EXAMPLES**

```zig
const was = rb.SetSourcePlugged(source, false);
```

## SetSourcePri

Gives a source another priority, and with it another place on the list.

**SYNOPSIS**

```zig
fn SetSourcePri(rb: *RtaBase, source: *rta.AudioSource, pri: i8) i8
```

**SINCE**

1.7. LVO -168.

**INPUTS**

- `source` - the source.
- `pri` - its priority from now on, as `RTAA_Priority` gives one at
  `CreateSourceTagList`.

**RESULT**

The priority it had.

**BEHAVIOR**

The source is taken off the list and put back where `pri` places it:
before every source of a lower priority, after those of the same
one, as a source just made is. So `NextSource` walks it in its new
place from then on, and the first source - the way in audio.device
records from - may be another. A source deleted while it is started,
already off the list (`AUDIOSRCF_GONE`), only has its priority
changed.

A source that is started goes on as it was: what records from it is
not told, and records from it until it stops it.

**CONTEXT**

- Waits: yes, while another task holds the list.
- Interrupts: no.
- Locks: no spinlock may be held: it waits for a lock.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated. `source` must still be one, which the caller
agrees on with any task that may delete it - its driver, which made
it, is the one that calls this.

**NOTES**

For a driver whose part can tell what is plugged into it: a
microphone plugged into a jack after the start rises above the
microphone built into the machine, and falls below it again once it
is pulled out (`SetSourcePlugged` says which it is).

**BUGS**

None known.

**SEE ALSO**

`NextSource`, `SetSourcePlugged`, `CreateSourceTagList`

**EXAMPLES**

```zig
_ = rb.SetSourcePri(source, if (plugged) 30 else -10);
```

## SinkBuffer

The next buffer of a running sink to fill.

**SYNOPSIS**

```zig
fn SinkBuffer(rb: *RtaBase, sink: *rta.AudioSink) ?[*]i16
```

**SINCE**

1.0. LVO -72.

**INPUTS**

- `sink` - a started sink.

**RESULT**

The buffer: `buffer_frames` stereo frames of 16-bit samples, the two
halves of each as the mode's `sides` says - one the output has played
and not yet come back to. Null when the caller has had every buffer
played since, or the sink is not started. A buffer lost was played
again, and the sink counts it in `underruns`.

**BEHAVIOR**

A caller woken late gets the oldest buffer played that it has not
had, while the output is not playing it again; call again until null.
Only buffers past that are lost and counted. A driver that keeps only
the buffer played last hands that one, and counts the ones before it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do: the one that started the sink.

**OWNERSHIP**

The buffer is the caller's to write until `PlaySinkBuffer`, which is
due before the output comes round to it: `buffers - 1` buffers' time
for the one played last, less for one handed to a caller woken late.
It stays the sink's memory.

**BUGS**

None known.

**SEE ALSO**

`PlaySinkBuffer`, `StartSink`

**EXAMPLES**

```zig
while (rb.SinkBuffer(sink)) |frames| {
    mix(frames[0 .. sink.buffer_frames * 2]);
    _ = rb.PlaySinkBuffer(sink, frames);
}
```

## SinkControl

Asks a sink's driver for something: one of the codes every sink reads alike, or one of its own.

**SYNOPSIS**

```zig
fn SinkControl(rb: *RtaBase, sink: *rta.AudioSink, what: u32, value: isize) isize
```

**SINCE**

1.0. LVO -80.

**INPUTS**

- `sink` - the sink.
- `what` - `AUDIOCTRL_VOLUME`, or the driver's own code,
  `AUDIOCTRL_DRIVER` and up.
- `value` - what goes with it.

**RESULT**

What the driver answers, or `RTAERR_NOT_SUPPORTED` for a code it does
not know or a driver that takes none.

**BEHAVIOR**

Passed on to the driver unchanged. `AUDIOCTRL_VOLUME` sets the output's
volume at its part and answers the gain left for the buffers
(`sdk/libs/rta/sinks.zig`); a sink that answers RTAERR_NOT_SUPPORTED to
it has no volume of its own.

**CONTEXT**

- Waits: yes, if the driver does.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

As the driver documents the code; nothing is kept from `value` for
`AUDIOCTRL_VOLUME`.

**BUGS**

None known.

**SEE ALSO**

`StartSink`, `PlaySinkBuffer`

**EXAMPLES**

```zig
const rest = rb.SinkControl(sink, rta.sinks.AUDIOCTRL_VOLUME, rta.sinks.AUDIOGAIN_UNITY / 2);
const gain: u32 = if (rest < 0) rta.sinks.AUDIOGAIN_UNITY / 2 else @intCast(rest);
```

## SinkMode

The mode a sink is in.

**SYNOPSIS**

```zig
fn SinkMode(rb: *RtaBase, sink: *rta.AudioSink) ?*rta.AudioMode
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `sink` - the sink.

**RESULT**

Its mode: the rate it runs at, the bits a sample its part takes, how
many sides are heard and what the halves of a frame carry.

**BEHAVIOR**

A sink is made in the mode its driver marked the default, so every
sink is in one.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The mode is the sink's, alive as long as the sink is.

**BUGS**

None known.

**SEE ALSO**

`StartSink`, `CreateSinkTagList`

**EXAMPLES**

```zig
const mode = rb.SinkMode(sink).?;
const step = mixer.stepFor(stream_rate, mode.rate);
```

## SourceBuffer

The next buffer a running source has filled.

**SYNOPSIS**

```zig
fn SourceBuffer(rb: *RtaBase, source: *rta.AudioSource) ?[*]const i16
```

**SINCE**

1.3. LVO -152.

**INPUTS**

- `source` - a started source.

**RESULT**

The buffer: `buffer_frames` stereo frames of 16-bit samples, the two
halves of each as the mode's `sides` says - one the part has filled
whole. Null when the caller has had every buffer filled since, or the
source is not started. A buffer lost is counted in `overruns`.

**BEHAVIOR**

A caller woken late gets the oldest buffer filled that it has not
had, while that is whole and the part is not writing it again; call
again until null. Only buffers past that are lost and counted. A
driver that keeps only the buffer filled last hands that one, and
counts the ones before it.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do: the one that started the source.

**OWNERSHIP**

The buffer is the source's memory, the caller's to read until the ring
comes round to it: `buffers - 1` buffers' time for the one filled
last, less for one handed to a caller woken late.

**BUGS**

None known.

**SEE ALSO**

`StartSource`, `SinkBuffer`

**EXAMPLES**

```zig
while (rb.SourceBuffer(source)) |frames| {
    keep(frames[0 .. source.buffer_frames * 2]);
}
```

## StartAudioTransport

Starts a line for a sink.

**SYNOPSIS**

```zig
fn StartAudioTransport(rb: *RtaBase, io: *rta.AudioTransport, mode: *const rta.AudioMode, task: *exec.Task, signal_mask: u32) i32
```

**SINCE**

1.0. LVO -92.

**INPUTS**

- `io` - the line.
- `mode` - the sink's mode: the rate and the bits a sample to clock
  the line for.
- `task` - the task that fills the buffers.
- `signal_mask` - the signal raised on it each time a buffer has been
  played.

**RESULT**

`RTAERR_OK`; `RTAERR_IN_USE` for a line already started, or one whose
pads another driver holds; `RTAERR_BAD_MODE` for a rate the line
cannot be clocked for; `RTAERR_NO_OUTPUT` when no DMA channel is free.

**BEHAVIOR**

The line's clocks run, its pads are taken from gpio.resource and
driven, and the ring starts on silence. A sink's driver calls it from
its own start, at the point its part wants the clocks: a codec after
it has been set up, before its volume goes up. Nothing is left taken
when it fails.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The pads, a DMA channel and the ring's memory are the line's until
`StopAudioTransport`.

**BUGS**

None known.

**SEE ALSO**

`StopAudioTransport`, `AudioTransportBuffer`, `StartSink`

**EXAMPLES**

```zig
const code = rb.StartAudioTransport(io, mode, task, signal_mask);
if (code != rta.errors.RTAERR_OK) return code;
```

## StartAudioTransportInput

Starts a line's way in for a source.

**SYNOPSIS**

```zig
fn StartAudioTransportInput(rb: *RtaBase, io: *rta.AudioTransport, mode: *const rta.AudioMode, task: *exec.Task, signal_mask: u32) i32
```

**SINCE**

1.3. LVO -156.

**INPUTS**

- `io` - the line.
- `mode` - the source's mode: the rate and the bits a sample to read
  the part at.
- `task` - the task that takes the buffers.
- `signal_mask` - the signal raised on it each time a buffer has been
  filled.

**RESULT**

`RTAERR_OK`; `RTAERR_IN_USE` for a way in already started, or pads
another driver holds; `RTAERR_BAD_MODE` for a rate the line cannot be
clocked for, or another than its way out runs at;
`RTAERR_NO_INPUT` for a line whose part has no data pad toward the
chip, or when no DMA channel is free; `RTAERR_NOT_SUPPORTED` for a
line that has no way in.

**BEHAVIOR**

The line's way in starts beside its way out, on the same clocks: the
part's data comes into a ring of its own, and `signal_mask` is raised
each time a buffer of it is full. A line whose way out is not playing
is started with its clocks - the part needs them to send - and its way
out plays silence. A source's driver calls it from its own start, once
its part is set up to send. Nothing is left taken when it fails.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The pads, a DMA channel and the ring's memory are the line's until both
its ways have stopped.

**BUGS**

None known.

**SEE ALSO**

`StopAudioTransportInput`, `AudioTransportInput`, `StartSource`

**EXAMPLES**

```zig
const code = rb.StartAudioTransportInput(io, mode, task, signal_mask);
if (code != rta.errors.RTAERR_OK) return code;
```

## StartSink

Brings an output up and starts the ring it runs on.

**SYNOPSIS**

```zig
fn StartSink(rb: *RtaBase, sink: *rta.AudioSink, task: *exec.Task, signal_mask: u32) i32
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `sink` - the sink.
- `task` - the task that fills its buffers.
- `signal_mask` - the signal to raise on it each time a buffer has
  been played.

**RESULT**

`RTAERR_OK`; `RTAERR_IN_USE` for a sink already started;
`RTAERR_NOT_SUPPORTED` for one whose driver cannot start it; or what
the driver answered - `RTAERR_NO_OUTPUT` for a part that is not
there, `RTAERR_IO` for one that does not answer on its bus.

**BEHAVIOR**

The driver brings its part up in the sink's mode - a codec set up over
its bus, an amplifier switched on - and starts the ring on silence.
From then on, every time a buffer has been played, `signal_mask` is
raised on `task`, which then takes the next buffer with `SinkBuffer`
and hands it back filled with `PlaySinkBuffer`. Nothing is left taken
when it fails.

**CONTEXT**

- Waits: yes. A codec is reset and set up over its bus.
- Interrupts: no.
- Locks: no spinlock may be held: the driver waits.
- Process: a Task will do. Call it on `task`: the driver may make
  ports and signals of that task's own.

**OWNERSHIP**

The sink is the caller's to play through until `StopSink`; what the
driver took - pads, a DMA channel, memory - is the sink's meanwhile.

**BUGS**

None known.

**SEE ALSO**

`StopSink`, `SinkBuffer`, `PlaySinkBuffer`

**EXAMPLES**

```zig
if (rb.StartSink(sink, sys.FindTask(null).?, mask) != rta.errors.RTAERR_OK) return false;
```

## StartSource

Brings a way in up and starts the ring it runs on.

**SYNOPSIS**

```zig
fn StartSource(rb: *RtaBase, source: *rta.AudioSource, mode: ?*rta.AudioMode, task: *exec.Task, signal_mask: u32) i32
```

**SINCE**

1.3. LVO -144.

**INPUTS**

- `source` - the source.
- `mode` - one of its modes to record in, or null for its default.
- `task` - the task that takes its buffers.
- `signal_mask` - the signal to raise on it each time a buffer has
  been filled.

**RESULT**

`RTAERR_OK`; `RTAERR_IN_USE` for a source already started;
`RTAERR_BAD_MODE` for a mode that is not the source's, or one at
another rate than its line already runs at; `RTAERR_NOT_SUPPORTED`
for a source whose driver cannot start it; or what the driver
answered - `RTAERR_NO_INPUT` for a part that is not there, `RTAERR_IO`
for one that does not answer on its bus.

**BEHAVIOR**

The driver brings its part up in that mode - a codec's converter
switched on over its bus - and starts the ring. From then on, every
time a buffer has been filled, `signal_mask` is raised on `task`, which
takes it with `SourceBuffer`. The mode is the source's `mode` from
then on. A source on a line whose way out is playing is started at the
rate it plays at, or refused: the caller picks the mode that has it.
Nothing is left taken when it fails. The task and the signal are
kept: a source deleted while it runs raises the signal on the task
(`DeleteSource`).

**CONTEXT**

- Waits: yes. A codec is set up over its bus.
- Interrupts: no.
- Locks: no spinlock may be held: the driver waits.
- Process: a Task will do. Call it on `task`: the driver may make
  ports and signals of that task's own.

**OWNERSHIP**

The source is the caller's to record from until `StopSource`; what the
driver took - pads, a DMA channel, memory - is the source's meanwhile.

**BUGS**

None known.

**SEE ALSO**

`StopSource`, `SourceBuffer`, `NextSourceMode`, `StartSink`

**EXAMPLES**

```zig
if (rb.StartSource(source, null, sys.FindTask(null).?, mask) != rta.errors.RTAERR_OK) return false;
```

## StopAudioTransport

Stops a line.

**SYNOPSIS**

```zig
fn StopAudioTransport(rb: *RtaBase, io: *rta.AudioTransport) void
```

**SINCE**

1.0. LVO -96.

**INPUTS**

- `io` - the line.

**RESULT**

None.

**BEHAVIOR**

The ring stops, its interrupt is taken out, and the DMA channel, the
memory and the pads are given back. A line that is not started is left
alone.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Everything `StartAudioTransport` took is given back.

**BUGS**

None known.

**SEE ALSO**

`StartAudioTransport`, `StopSink`

**EXAMPLES**

```zig
rb.StopAudioTransport(io);
```

## StopAudioTransportInput

Stops a line's way in.

**SYNOPSIS**

```zig
fn StopAudioTransportInput(rb: *RtaBase, io: *rta.AudioTransport) void
```

**SINCE**

1.3. LVO -160.

**INPUTS**

- `io` - the line.

**RESULT**

None.

**BEHAVIOR**

The way in's ring stops and its interrupt is taken out. A line whose
way out still plays goes on playing; one that ran only for the way in
stops, and its DMA channel, memory and pads are given back. A way in
that is not started is left alone.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

What `StartAudioTransportInput` took is given back once nothing else
runs on it.

**BUGS**

None known.

**SEE ALSO**

`StartAudioTransportInput`, `StopSource`

**EXAMPLES**

```zig
rb.StopAudioTransportInput(io);
```

## StopSink

Stops an output.

**SYNOPSIS**

```zig
fn StopSink(rb: *RtaBase, sink: *rta.AudioSink) void
```

**SINCE**

1.0. LVO -68.

**INPUTS**

- `sink` - the sink.

**RESULT**

None.

**BEHAVIOR**

The driver switches its part off - the amplifier first, so the speaker
does not hear the clocks stop - stops the ring and gives back what
`StartSink` took. A sink that is not started is left alone. Since 1.4,
one deleted while it was started (`AUDIOSF_GONE`) is given back now,
as `DeleteSink` gives back one that is stopped.

**CONTEXT**

- Waits: yes, if the driver does.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do. Call it on the task that started the sink.

**OWNERSHIP**

The pads, the DMA channel and the memory are given back; the sink may
be started again, or deleted. A sink that was gone is gone: it may not
be used after.

**BUGS**

None known.

**SEE ALSO**

`StartSink`, `DeleteSink`

**EXAMPLES**

```zig
rb.StopSink(sink);
```

## StopSource

Stops a way in.

**SYNOPSIS**

```zig
fn StopSource(rb: *RtaBase, source: *rta.AudioSource) void
```

**SINCE**

1.3. LVO -148.

**INPUTS**

- `source` - the source.

**RESULT**

None.

**BEHAVIOR**

The driver stops the ring, switches its part's converter off and gives
back what `StartSource` took. A line whose way out still plays goes on
playing. A source that is not started is left alone. Since 1.6, one
deleted while it was started (`AUDIOSRCF_GONE`) is given back now, as
`DeleteSource` gives back one that is stopped.

**CONTEXT**

- Waits: yes, if the driver does.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do. Call it on the task that started the
  source.

**OWNERSHIP**

The pads, the DMA channel and the memory are given back; the source
may be started again, or deleted. A source that was gone is gone: it
may not be used after.

**BUGS**

None known.

**SEE ALSO**

`StartSource`, `DeleteSource`

**EXAMPLES**

```zig
rb.StopSource(source);
```

## UnlockRtaDrivers

Lets the driver list go.

**SYNOPSIS**

```zig
fn UnlockRtaDrivers(rb: *RtaBase) void
```

**SINCE**

1.0. LVO -36.

**INPUTS**

None.

**RESULT**

None.

**BEHAVIOR**

Undoes one `LockRtaDrivers`.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: the caller holds the list.
- Process: a Task will do.

**OWNERSHIP**

A driver found while the list was held may come off it from now on.

**BUGS**

None known.

**SEE ALSO**

`LockRtaDrivers`

**EXAMPLES**

```zig
rb.UnlockRtaDrivers();
```
