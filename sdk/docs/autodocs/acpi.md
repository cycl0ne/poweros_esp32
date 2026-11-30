# acpi.resource

acpi.resource's functions: the firmware's namespace - a name found by
its path, the devices gone through, what a device uses, read from its
resource template, the firmware's tables loaded and the machine
started, and whether it is, a name's value read or its method run and
a value written as text, and a name's path -, where the firmware's
tables are, and what the firmware's code tells the system: its
notifications, and the machine's events it runs on. A resource: no
Open or Close, its first function in the first slot. The base comes
from OpenResource("acpi.resource").

Generated from the source by `./zig build autodoc`.

## Index

- [AddAcpiNotify](#addacpinotify) - Asks to be told each time the firmware's code notifies `node`.
- [EnterAcpiState](#enteracpistate) - The machine put into the sleep state `state`, as its firmware describes it.
- [EvaluateAcpi](#evaluateacpi) - What a name holds, or what its method answers.
- [FindAcpiNode](#findacpinode) - The name at `path` from `scope`.
- [FormatAcpiValue](#formatacpivalue) - A value as text.
- [FreeAcpiResources](#freeacpiresources) - The block GetAcpiResources answered given back.
- [FreeAcpiValue](#freeacpivalue) - What EvaluateAcpi answered, given back.
- [GetAcpiEvents](#getacpievents) - The machine's events the resource serves.
- [GetAcpiPath](#getacpipath) - A name's path from the root, as text.
- [GetAcpiResources](#getacpiresources) - The resources of `node`'s template, decoded.
- [GetAcpiTableRoot](#getacpitableroot) - Where the firmware's tables are.
- [IsAcpiStarted](#isacpistarted) - Whether StartAcpi has started the machine.
- [NextAcpiDevice](#nextacpidevice) - The device after `old` whose identity or compatible identity is `id`.
- [NextAcpiNotify](#nextacpinotify) - The oldest notification for a request that it has not taken.
- [NextAcpiZone](#nextacpizone) - The thermal zone after `old`.
- [RemAcpiNotify](#remacpinotify) - No more notifications for a request.
- [SetAcpiWake](#setacpiwake) - What wakes the machine from a sleep state, turned on or off.
- [StartAcpi](#startacpi) - The firmware's tables loaded, and the machine started.

## AddAcpiNotify

Asks to be told each time the firmware's code notifies `node`.

**SYNOPSIS**

```zig
fn AddAcpiNotify(ab: *AcpiBase, node: ?*acpi.AcpiNode, task: *exec.Task, signals: u32) ?*acpi.AcpiNotify
```

**SINCE**

1.6. LVO -36.

**INPUTS**

- `node` - the device, processor or thermal zone (FindAcpiNode,
  NextAcpiDevice); null for every one of them.
- `task` - who is told.
- `signals` - what it is told with, the task's own signals.

**RESULT**

The request, or null without memory.

**BEHAVIOR**

From now on, each time the bytecode's Notify names `node` - or any
node, where it is null - `signals` are sent to `task`, and the
notification is kept for the request to take with NextAcpiNotify:
what it is about and its value. Signals do not count, so a task woken
takes every notification that waits, until NextAcpiNotify answers
false. Only what is sent after the call reaches the request.

A notification is sent by the firmware's methods: those the machine's
events run (StartAcpi turns the events on), those the start runs, and
those EvaluateAcpi runs. The start sends one of its own as it ends,
about the root, to requests for any node (ACPI_NOTIFY_STARTED): a
request made before StartAcpi learns by it that the devices the
firmware describes are there to be found.

**CONTEXT**

- Waits: for the namespace, while a method changes it.
- Interrupts: no.
- Locks: takes the namespace.
- Process: a Task will do.

**OWNERSHIP**

The request is the resource's until RemAcpiNotify gives it back,
which the caller does before `task` ends or frees `signals`.

**NOTES**

The resource keeps the last 32 notifications: a request that falls
further behind than that is told how many it missed
(AcpiNotice.missed).

**BUGS**

None known.

**SEE ALSO**

`NextAcpiNotify`, `RemAcpiNotify`, `FindAcpiNode`

**EXAMPLES**

```zig
const button = ab.NextAcpiDevice(null, "PNP0C0C") orelse return;
const bit = sys.AllocSignal(-1);
const request = ab.AddAcpiNotify(button, sys.FindTask(null).?, @as(u32, 1) << @intCast(bit)) orelse return;
defer ab.RemAcpiNotify(request);
```

## EnterAcpiState

The machine put into the sleep state `state`, as its firmware describes it.

**SYNOPSIS**

```zig
fn EnterAcpiState(ab: *AcpiBase, state: u32) u32
```

**SINCE**

1.7. LVO -52.

**INPUTS**

- `state` - the sleep state (ACPI_STATE_*): ACPI_STATE_OFF, the one
  this enters.

**RESULT**

None where the machine goes off: the call does not return. Where it
returns, why the machine is still running - ACPIERR_NOT_STARTED, the
firmware's code not started; ACPIERR_NO_STATE, no `\_S5` that holds
two values, no control block, or another state than off;
ACPIERR_NOT_ENTERED, the machine asked and still running.

**BEHAVIOR**

The firmware is told first: `\_TTS(5)` and `\_PTS(5)` where it has
them, and `\_SI._SST(0)`, its indicators off; a method that ends with
an error is said in the log, and the machine goes off all the same.
Then every general event is turned off and cleared, and every fixed
event's status - the wake status among them - cleared, so that nothing
raised before wakes the machine at once; the fixed events' enable bits
are kept, so that the clock's alarm, where SetAcpiWake turned it on,
wakes the machine as it comes. `\_S5`'s two values - a
package's first two integers, or the two low bytes of a single one -
are written into the two control blocks as their sleep type, the
first into the first and the second into the second, and then again
with the bit that enters the state; the rest of each block is kept.
Nothing is asked of the drives: the caller has stopped them.

A machine still running ten seconds after the write is asked again,
and one still running a second after that is given its events back,
and the call answers ACPIERR_NOT_ENTERED.

**CONTEXT**

- Waits: for the namespace, while another reads or changes it; for as
  long as the firmware's methods take; up to eleven seconds where the
  machine does not go off.
- Interrupts: no - from a task.
- Locks: takes the namespace for itself, and holds the event server
  off for the two writes.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

It is a service's to call - power.resource's PowerOff, on a machine
whose firmware describes its sleep states - and not a program's: a
program turns the machine off through power.resource, which stops the
drives first and goes another way where there is no `\_S5`.

**BUGS**

The sleeping states S1 to S4 are not entered: ACPIERR_NO_STATE. A
machine that leaves its control blocks out of the fixed description
and has sleep registers of its own instead is not put to sleep either.

**SEE ALSO**

`StartAcpi`, `SetAcpiWake`, power.resource's `PowerOff`

**EXAMPLES**

```zig
const why = ab.EnterAcpiState(acpi.ACPI_STATE_OFF);
// still here: why says what kept the machine on
```

## EvaluateAcpi

What a name holds, or what its method answers.

**SYNOPSIS**

```zig
fn EvaluateAcpi(ab: *AcpiBase, scope: ?*acpi.AcpiNode, path: ?[*:0]const u8, args: ?[*]const acpi.AcpiValue, count: u32, err: ?*u32) ?*acpi.AcpiValue
```

**SINCE**

1.3. LVO -24.

**INPUTS**

- `scope` - where `path` starts; null for the root.
- `path` - the name, as FindAcpiNode takes it ("\\_SB.PCI0._STA",
  "_HID" from a device); null or empty for `scope` itself.
- `args` - the values a method is given, Arg0 first; null for none.
- `count` - how many there are at `args`, at most seven.
- `err` - where the reason for no answer is put (ACPIERR_*), and
  ACPIERR_OK where there is one; null where it is not wanted.

**RESULT**

The value, in one block the caller gives back with FreeAcpiValue;
null where there is none: ACPIERR_NOT_FOUND where there is no such
name, ACPIERR_BAD_ARGS where an argument is no kind of data or there
are more than seven, ACPIERR_FAILED where the method or the read
ended with an error, ACPIERR_NO_MEMORY.

**BEHAVIOR**

A method is run with the arguments, and its answer is the value -
ACPI_VALUE_NONE where it answered nothing. Any other name is read
as the bytecode reads one: an integer, a string, a buffer or a
package as it holds it, a field or a buffer's field read from where
it is - its region reached, under `\_GL` where its lock rule says.
A name that holds no data - a device, a mutex, a region - is
ACPI_VALUE_OTHER: the name, and what kind of object it holds; one
that holds nothing is ACPI_VALUE_NONE. Arguments are not given to
what is not a method.

A package's values follow it in the block, each element a value of
its own. An element that names an integer, a string, a buffer or a
package is what the name holds. One that names a field is the value
read as the method ran, where a method made the package, and the
field's name in a table's own package (ACPI_VALUE_REFERENCE), as one
that names a device, a method or another kind only a name holds is.
A method that answers a reference to a package's element or to a
local is answered what it refers to.
Strings and buffers are copied into the block; nothing in it changes
when the namespace does.

**CONTEXT**

- Waits: for the namespace; for the method, which may sleep or wait
  for the machine.
- Interrupts: no.
- Locks: takes the namespace for itself, given up while a method
  sleeps.
- Process: a Task will do.

**OWNERSHIP**

The answer is the caller's, given back with FreeAcpiValue; the nodes
it names are the resource's. `path` and `args` are the caller's, read
during the call.

**NOTES**

What a method does is the firmware's: one may change the machine -
`\_PTS` prepares it to go off. Before StartAcpi the namespace holds
the names it starts with alone.

Packages are answered eight deep; one inside the eighth is a
package of no values.

**BUGS**

None known.

**SEE ALSO**

`FreeAcpiValue`, `FindAcpiNode`, `StartAcpi`

**EXAMPLES**

```zig
var err: u32 = 0;
if (ab.EvaluateAcpi(device, "_STA", null, 0, &err)) |value| {
    defer ab.FreeAcpiValue(value);
    if (value.kind == acpi.ACPI_VALUE_INTEGER and value.integer & acpi.ACPI_STA_PRESENT != 0) {
        // the device is there
    }
}
```

## FindAcpiNode

The name at `path` from `scope`.

**SYNOPSIS**

```zig
fn FindAcpiNode(ab: *AcpiBase, scope: ?*acpi.AcpiNode, path: [*:0]const u8) ?*acpi.AcpiNode
```

**SINCE**

1.0. LVO -4.

**INPUTS**

- `scope` - the name the path starts from; null for the root.
- `path` - names of up to four characters, separated by dots: from
  the root where it starts with `\` ("\\_SB.PCI0"), from as many
  scopes above `scope` as it has `^` in front ("^_PRT"), from `scope`
  itself otherwise ("PCI0._HID"). A name shorter than four characters
  is filled out with `_`, as the bytecode writes it: "_SB" is "_SB_".
  Lower-case letters are taken as upper-case.

**RESULT**

The node, or null where the path names nothing - one of its names is
not there, it goes above the root - or is not a path.

**BEHAVIOR**

Every name of the path must be there, each among the children of the
one before. A single name is looked for in `scope` alone, never in the
scopes above it as the bytecode's own references are: the device's
`_HID` is the device's, not its parent's. A name that is another name
for a node (an Alias) answers that node. "\\" alone is the root.

**CONTEXT**

- Waits: for the namespace, while a method changes it.
- Interrupts: no.
- Locks: takes the namespace, shared with other readers.
- Process: a Task will do.

**OWNERSHIP**

The node is the resource's and stays where it is for as long as the
system runs.

**NOTES**

On a machine whose firmware has no tables, or before any are loaded,
the namespace has only the names it starts with: `\_GPE`, `\_PR`,
`\_SB`, `\_SI`, `\_TZ`, `\_REV`, `\_OS`, `\_GL` and `\_OSI`.

**BUGS**

None known.

**SEE ALSO**

`NextAcpiDevice`

**EXAMPLES**

```zig
const pci = ab.FindAcpiNode(null, "\\_SB.PCI0") orelse return;
const routing = ab.FindAcpiNode(pci, "_PRT");
```

## FormatAcpiValue

A value as text.

**SYNOPSIS**

```zig
fn FormatAcpiValue(ab: *AcpiBase, value: ?*const acpi.AcpiValue, flags: u32, buffer: [*]u8, size: u32) u32
```

**SINCE**

1.17. LVO -72.

**INPUTS**

- `value` - what EvaluateAcpi answered, a value inside it, or one the
  caller made; null writes no text.
- `flags` - ACPI_FORMATF_*: an integer in hexadecimal, in decimal or
  in both, a string in quotes, an integer read as an identity.
- `buffer` - where the text goes.
- `size` - how many bytes `buffer` has, the NUL among them; 0 writes
  nothing.

**RESULT**

The length of the text written, without its NUL.

**BEHAVIOR**

- An integer in hexadecimal, "0x1F"; in decimal, "31", where `flags`
  has ACPI_FORMATF_DECIMAL and not ACPI_FORMATF_HEX; in both, "0x1F
  (31)", where it has both. With ACPI_FORMATF_IDENTITY an integer
  that is a compressed EISA identity, as `_HID` and `_CID` give one,
  is the seven characters it stands for instead: "PNP0A08".
- A string as it is, in double quotes where `flags` has
  ACPI_FORMATF_QUOTED.
- A buffer's bytes in hexadecimal, two digits each, a space between
  them: "8A 2B 00".
- A package's values, each written as above, a space between them -
  the identities a `_CID` lists, "PNP0A08 PNP0A03"; a package inside
  it in braces, "{0x1 0x2}", one eight deep as "{...}"; a value nothing
  was put in as "-", so that each keeps its place.
- A name a value refers to, or one that holds no data - a device, a
  method -, by its path: "\_SB.LNKA".
- A value that is none, given on its own: no text.

A byte of a string that is no printable character is written as "?",
so that the text is plain ASCII whatever the firmware put in it. A
text longer than `buffer` is cut, and still ends with its NUL.

**CONTEXT**

- Waits: for the namespace, for the path of a name, while a method
  changes it.
- Interrupts: no.
- Locks: takes the namespace, shared with other readers, for each
  path.
- Process: a Task will do.

**OWNERSHIP**

`value` and `buffer` are the caller's; nothing is kept.

**NOTES**

The text is the same in every language: numbers, the firmware's own
strings and names. What a value is - "a package of 3", "a device" -
is the caller's to say, in its own words.

**BUGS**

None known.

**SEE ALSO**

`EvaluateAcpi`, `GetAcpiPath`

**EXAMPLES**

```zig
var text: [64]u8 = undefined;
if (ab.EvaluateAcpi(device, "_HID", null, 0, null)) |identity| {
    defer ab.FreeAcpiValue(identity);
    _ = ab.FormatAcpiValue(identity, acpi.ACPI_FORMATF_IDENTITY, &text, text.len);
}
```

## FreeAcpiResources

The block GetAcpiResources answered given back.

**SYNOPSIS**

```zig
fn FreeAcpiResources(ab: *AcpiBase, resources: ?*acpi.AcpiResources) void
```

**SINCE**

1.2. LVO -16.

**INPUTS**

- `resources` - what GetAcpiResources answered; null does nothing.

**RESULT**

None.

**BEHAVIOR**

The block goes back to the resource's memory whole: the entries and
every array and name they point at.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

Nothing of the block may be used after.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`GetAcpiResources`

**EXAMPLES**

```zig
const resources = ab.GetAcpiResources(device, null) orelse return;
defer ab.FreeAcpiResources(resources);
```

## FreeAcpiValue

What EvaluateAcpi answered, given back.

**SYNOPSIS**

```zig
fn FreeAcpiValue(ab: *AcpiBase, value: ?*acpi.AcpiValue) void
```

**SINCE**

1.3. LVO -28.

**INPUTS**

- `value` - what EvaluateAcpi answered; null does nothing.

**RESULT**

None.

**BEHAVIOR**

The block the value is in - with every value, text and byte it
points at - goes back to the resource's memory.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The block is the resource's again: nothing in it may be read after.

**NOTES**

Only the value EvaluateAcpi answered is given back, never one of the
values inside it.

**BUGS**

None known.

**SEE ALSO**

`EvaluateAcpi`

**EXAMPLES**

```zig
const value = ab.EvaluateAcpi(null, "\\_SB.PCI0._HID", null, 0, null) orelse return;
defer ab.FreeAcpiValue(value);
```

## GetAcpiEvents

The machine's events the resource serves.

**SYNOPSIS**

```zig
fn GetAcpiEvents(ab: *AcpiBase, events: ?[*]acpi.AcpiEvent, count: u32) u32
```

**SINCE**

1.6; the embedded controller's event since 1.8, the clock's
alarm turned on since 1.9. LVO -48.

**INPUTS**

- `events` - where they go; null only counts them.
- `count` - how many `events` has room for.

**RESULT**

How many there are, which may be more than `count`: the first `count`
of them are written.

**BEHAVIOR**

The fixed events the resource answers come first (ACPI_EVENT_FIXED,
`number` ACPI_FIXED_*): the firmware giving back the lock it shares,
where the machine has one; the sleep button, where it is fixed
hardware; the clock's alarm, where the fixed block reports it - on
while SetAcpiWake has the machine wake on it, and off again once it
came. Then
each general event (ACPI_EVENT_GENERAL, by its number) that has a
method, that wakes the machine, that is the embedded controller's, or
that was raised: whether it is level-triggered, has a method, wakes
the machine, is on and is the controller's (ACPI_EVENTF_*), and how
many times it was raised since StartAcpi turned the events on. An
event wakes the machine where a device's `_PRW` names it, whether the
device is there or not, but for the buttons' and the lid's: theirs is
an event of the running machine too. The controller's event is raised
once each time the controller's status changes and runs the methods
its answers name (`_Qxx`), with no method of its own; it is on
whether it wakes the machine or not. The power button is
power.resource's, and not among them.

Before StartAcpi, and on a machine without the fixed hardware, there
are none.

**CONTEXT**

- Waits: for the namespace, while a method changes it.
- Interrupts: no.
- Locks: takes the namespace, shared with other readers.
- Process: a Task will do.

**OWNERSHIP**

`events` is the caller's.

**NOTES**

The counts go on while the call reads them: two calls a second apart
say how often each was raised in between.

**BUGS**

None known.

**SEE ALSO**

`StartAcpi`, `AddAcpiNotify`, `SetAcpiWake`

**EXAMPLES**

```zig
var events: [64]acpi.AcpiEvent = undefined;
const count = @min(ab.GetAcpiEvents(&events, events.len), events.len);
for (events[0..count]) |event| {
    if (event.flags & acpi.ACPI_EVENTF_ENABLED != 0) on += 1;
}
```

## GetAcpiPath

A name's path from the root, as text.

**SYNOPSIS**

```zig
fn GetAcpiPath(ab: *AcpiBase, node: ?*acpi.AcpiNode, buffer: [*]u8, size: u32) u32
```

**SINCE**

1.3. LVO -32.

**INPUTS**

- `node` - the name; null answers 0 and writes nothing.
- `buffer` - where the path goes.
- `size` - how many bytes `buffer` has, the NUL among them; 0 writes
  nothing.

**RESULT**

The length of the path written, without its NUL.

**BEHAVIOR**

The path is the one FindAcpiNode finds the name by from the root:
`\`, then each name from the root's child down, with a `.` between
them and each without the `_` that fill it out to four characters -
"\_SB.PCI0.GPP0", "\_PR.C000". The root itself is "\". A path longer
than `buffer` is cut, and still ends with its NUL.

**CONTEXT**

- Waits: for the namespace, while a method changes it.
- Interrupts: no.
- Locks: takes the namespace, shared with other readers.
- Process: a Task will do.

**OWNERSHIP**

`buffer` is the caller's; the node is the resource's.

**NOTES**

A name is a path of at most 64 names below the root.

**BUGS**

None known.

**SEE ALSO**

`FindAcpiNode`, `NextAcpiDevice`

**EXAMPLES**

```zig
var path: [160]u8 = undefined;
_ = ab.GetAcpiPath(device, &path, path.len);
```

## GetAcpiResources

The resources of `node`'s template, decoded.

**SYNOPSIS**

```zig
fn GetAcpiResources(ab: *AcpiBase, node: ?*acpi.AcpiNode, err: ?*u32) ?*acpi.AcpiResources
```

**SINCE**

1.2. LVO -12.

**INPUTS**

- `node` - a device, a processor or a thermal zone, whose `_CRS` is
  read; or the name of a template itself - a `_PRS`, an `_AEI`, a
  name that holds a buffer, a method that answers one. Null is taken
  as a node without a template.
- `err` - where the reason goes when the answer is null (ACPIERR_*),
  and ACPIERR_OK when it is not; null where the caller does not ask.

**RESULT**

The resources, `count` of them at `items` in the template's order;
null where there are none to read: no template (ACPIERR_NO_TEMPLATE),
a method that ended with an error (ACPIERR_FAILED), bytes that are no
template (ACPIERR_BROKEN), no memory (ACPIERR_NO_MEMORY). A template
with nothing but its end tag answers no resources, not null.

**BEHAVIOR**

A method is run with no arguments, as often as the call is made: a
device's `_CRS` answers what it uses now, which its `_SRS` or the
firmware's own state may change. Each descriptor becomes one entry
(`AcpiResource`), of the kind that says what it is rather than which
descriptor it was: a fixed 32-bit memory range and a QWord memory
space are both ACPI_RES_MEMORY, an IRQ and an extended interrupt both
ACPI_RES_INTERRUPT; `descriptor` keeps which it was. The start and the
end of dependent functions in a `_PRS` are entries too
(ACPI_RES_CHOICE, ACPI_RES_CHOICES_END). A descriptor of a kind not
known is kept as ACPI_RES_UNKNOWN with its bytes; one of a known kind
that goes past the template, or whose length is not that kind's, ends
the call with ACPIERR_BROKEN, and the log says where. Bytes after the
end tag are not read; its checksum is not checked.

**CONTEXT**

- Waits: yes: for the namespace, and for as long as the firmware's
  method takes - it may sleep, wait for a mutex, or reach hardware.
- Interrupts: no.
- Locks: takes the namespace for itself while the method runs, given
  up while the method sleeps.
- Process: a Task will do.

**OWNERSHIP**

The block is the caller's until FreeAcpiResources gives it back: the
entries, and every array and name they point at, are in it, and none
of it changes.

**NOTES**

The numbers of an IRQ descriptor are the ISA bus's (ACPI_RESF_ISA);
those of an extended interrupt are global system interrupts. The
MADT's interrupt source overrides, which may move an ISA interrupt to
another GSI and change its trigger and polarity, are not applied.

**BUGS**

None known.

**SEE ALSO**

`FreeAcpiResources`, `FindAcpiNode`, `NextAcpiDevice`

**EXAMPLES**

```zig
const hpet = ab.NextAcpiDevice(null, "PNP0103") orelse return;
var err: u32 = acpi.ACPIERR_OK;
const resources = ab.GetAcpiResources(hpet, &err) orelse return;
defer ab.FreeAcpiResources(resources);
var base: u64 = 0;
for (resources.items[0..resources.count]) |resource| {
    if (resource.kind == acpi.ACPI_RES_MEMORY) base = resource.data.range.minimum;
}
```

## GetAcpiTableRoot

Where the firmware's tables are.

**SYNOPSIS**

```zig
fn GetAcpiTableRoot(ab: *AcpiBase) usize
```

**SINCE**

1.17. LVO -68.

**INPUTS**

None.

**RESULT**

The address of the tables' root - the structure that begins "RSD PTR
" and points at the list of them -, or 0 where the machine has none.

**BEHAVIOR**

The resource finds the root at cold start, where the board's firmware
part (expansion.library: PARTKIND_FIRMWARE, CHIP_ACPI) names it, and
keeps it only where its checksums and its list's hold. It is there
before StartAcpi, and the call answers the same before and after: the
tables are what the firmware left, and the start reads them without
changing them.

**CONTEXT**

- Waits: no.
- Interrupts: yes; it reads one address.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

The tables are the firmware's, in memory the system keeps and maps
where it is: a program reads them in place and never writes them.

**NOTES**

sdk.hardware.acpi reads them: `rootAt` the root and its list,
`headerOf` each table's header, `dsdtOf` and `facsOf` what the fixed
description points at. The root is the tables', not the namespace's -
that is `\`, which FindAcpiNode starts from where its scope is null.

**BUGS**

None known.

**SEE ALSO**

`StartAcpi`, `FindAcpiNode`

**EXAMPLES**

```zig
const root = hw.rootAt(ab.GetAcpiTableRoot()) orelse return;
var index: u32 = 0;
while (index < root.count) : (index += 1) {
    const header = hw.headerOf(root.table(index));
    // header.signature, header.length, header.sound
}
```

## IsAcpiStarted

Whether StartAcpi has started the machine.

**SYNOPSIS**

```zig
fn IsAcpiStarted(ab: *AcpiBase) bool
```

**SINCE**

1.16. LVO -64.

**INPUTS**

None.

**RESULT**

True once a StartAcpi has come back with ACPIERR_OK: the firmware's
tables loaded into the namespace, the machine started as the firmware
asks to be, its events served. False before that, while a start is
under way, and after starts that answered anything else.

**BEHAVIOR**

The call reads what the last start left, and runs nothing: it answers
at once, also while another task's start is under way. A start is
never undone, so true holds for as long as the machine runs. False
can turn true at any moment, by another task's StartAcpi; the
resource's own notification, ACPI_NOTIFY_STARTED about the root, tells
a task that asked for it (AddAcpiNotify) when.

**CONTEXT**

- Waits: no.
- Interrupts: yes; it reads one flag.
- Locks: none.
- Process: a Task will do.

**OWNERSHIP**

Nothing is handed over.

**NOTES**

Until the machine is started, the namespace holds the names it starts
with alone - of the devices, the scopes `\_SB` and `\_TZ` -, there are
no events, and EnterAcpiState and SetAcpiWake answer
ACPIERR_NOT_STARTED. A start that stopped the machine never came back:
after the machine is restarted its code is not started, and
`C:Acpi START` does not try again by itself.

**BUGS**

None known.

**SEE ALSO**

`StartAcpi`, `AddAcpiNotify`

**EXAMPLES**

```zig
if (!ab.IsAcpiStarted()) {
    // no events and no devices yet: StartAcpi starts the code
}
```

## NextAcpiDevice

The device after `old` whose identity or compatible identity is `id`.

**SYNOPSIS**

```zig
fn NextAcpiDevice(ab: *AcpiBase, old: ?*acpi.AcpiNode, id: ?[*:0]const u8) ?*acpi.AcpiNode
```

**SINCE**

1.0. LVO -8.

**INPUTS**

- `old` - the device the last call answered, or any other node; null
  to start at the beginning.
- `id` - the identity wanted, as the firmware writes it: a device's
  hardware identity ("PNP0C0C", "AMDI0030", "ACPI0007") or one it is
  compatible with; null for every device.

**RESULT**

The next device in the namespace's order that is there, or null after
the last.

**BEHAVIOR**

The namespace's order is the order the names were defined in, each
name followed by those inside it: `\_SB`, then its first device, the
devices inside that one, then its second device. A device is a name
that holds a Device; processors, thermal zones and power resources
are not.

Whether a device is there is its `_STA`'s to say: one whose `_STA`
says it is not present is passed over, and so are the devices inside
it unless it says it works. A device without a `_STA` is there; one
whose `_STA` ends with an error, or answers no integer, is not, but
those inside it are asked.

Its identity is its `_HID`, and the identities it is compatible with
its `_CID`: a string, the integer the source's `EisaId ("PNP0C0C")`
makes, or a package of either - each as the name holds it or as its
method answers it. `id` is matched against each exactly, as text,
upper and lower case being different.

**CONTEXT**

- Waits: for the namespace; for the methods of `_STA`, `_HID` and
  `_CID`.
- Interrupts: no.
- Locks: takes the namespace for itself, given up while a method
  sleeps.
- Process: a Task will do.

**OWNERSHIP**

The node is the resource's and stays where it is for as long as the
system runs. `id` is the caller's, read during the call.

**NOTES**

Before StartAcpi the namespace holds the names it starts with alone,
`\_SB` and `\_TZ` the devices among them. Since 1.3 a device's
`_STA` is asked, and an identity a method answers is read.

**BUGS**

None known.

**SEE ALSO**

`FindAcpiNode`

**EXAMPLES**

```zig
var button: ?*acpi.AcpiNode = null;
while (ab.NextAcpiDevice(button, "PNP0C0C")) |found| : (button = found) {
    // a power button the firmware describes
}
```

## NextAcpiNotify

The oldest notification for a request that it has not taken.

**SYNOPSIS**

```zig
fn NextAcpiNotify(ab: *AcpiBase, notify: *acpi.AcpiNotify, notice: *acpi.AcpiNotice) bool
```

**SINCE**

1.6. LVO -40.

**INPUTS**

- `notify` - the request, from AddAcpiNotify.
- `notice` - where the notification goes.

**RESULT**

True with `notice` filled in; false where none waits, and `notice` is
left as it was.

**BEHAVIOR**

The notifications are taken in the order they were sent, each once:
`node` is what it is about, `value` what it says (ACPI_NOTIFY_*, or
the node's kind's own from ACPI_NOTIFY_DEVICE_SPECIFIC on), `missed`
how many were sent before it, since the request last took one, that
the resource no longer keeps - not all of them need have been for
the request.

**CONTEXT**

- Waits: for the namespace, while a method changes it.
- Interrupts: no.
- Locks: takes the namespace, shared with other readers.
- Process: a Task will do.

**OWNERSHIP**

`notice` is the caller's; the node in it the resource's, good for as
long as the system runs.

**NOTES**

A request is one task's: two tasks taking from the same request take
each notification once between them.

**BUGS**

None known.

**SEE ALSO**

`AddAcpiNotify`, `RemAcpiNotify`, `GetAcpiPath`

**EXAMPLES**

```zig
_ = sys.Wait(signals);
var told: acpi.AcpiNotice = .{};
while (ab.NextAcpiNotify(request, &told)) {
    if (told.value == 0x80) pressed();
}
```

## NextAcpiZone

The thermal zone after `old`.

**SYNOPSIS**

```zig
fn NextAcpiZone(ab: *AcpiBase, old: ?*acpi.AcpiNode) ?*acpi.AcpiNode
```

**SINCE**

1.10. LVO -60.

**INPUTS**

- `old` - the zone the last call answered, or any other node; null to
  start at the beginning.

**RESULT**

The next thermal zone in the namespace's order, or null after the
last.

**BEHAVIOR**

The namespace's order is NextAcpiDevice's: the order the names were
defined in, each name followed by those inside it. A thermal zone is
a name that holds a ThermalZone - `\_TZ.TZ01`, or one inside a device
under `\_SB`. A zone has no `_STA` of its own and is always there;
one inside a device whose `_STA` says it is neither present nor
working is passed over with the device, and one inside a device that
works without being present is not.

**CONTEXT**

- Waits: for the namespace; for the `_STA` of the devices on the way.
- Interrupts: no.
- Locks: takes the namespace for itself, given up while a method
  sleeps.
- Process: a Task will do.

**OWNERSHIP**

The node is the resource's and stays where it is for as long as the
system runs.

**NOTES**

What a zone says of itself is read with EvaluateAcpi: its temperature
(`_TMP`), its hot and critical ones (`_HOT`, `_CRT`), how often it
wants to be read (`_TZP`), each in its own units. Before StartAcpi
the namespace holds the names it starts with alone, and no zone.

**BUGS**

None known.

**SEE ALSO**

`NextAcpiDevice`, `EvaluateAcpi`, `AddAcpiNotify`

**EXAMPLES**

```zig
var zone: ?*acpi.AcpiNode = null;
while (ab.NextAcpiZone(zone)) |found| : (zone = found) {
    // a thermal zone the firmware describes
}
```

## RemAcpiNotify

No more notifications for a request.

**SYNOPSIS**

```zig
fn RemAcpiNotify(ab: *AcpiBase, notify: ?*acpi.AcpiNotify) void
```

**SINCE**

1.6. LVO -44.

**INPUTS**

- `notify` - the request, from AddAcpiNotify; null does nothing.

**RESULT**

Nothing.

**BEHAVIOR**

The task is signalled no more for the request, and what it has not
taken is no longer its. A signal sent before the call may still be
set: the task clears it where it waits for those signals again.

**CONTEXT**

- Waits: for the namespace, while a method changes it.
- Interrupts: no.
- Locks: takes the namespace.
- Process: a Task will do.

**OWNERSHIP**

The request is the resource's again: nothing may use it after.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`AddAcpiNotify`, `NextAcpiNotify`

**EXAMPLES**

```zig
ab.RemAcpiNotify(request);
sys.FreeSignal(bit);
```

## SetAcpiWake

What wakes the machine from a sleep state, turned on or off.

**SYNOPSIS**

```zig
fn SetAcpiWake(ab: *AcpiBase, wakes: u32) u32
```

**SINCE**

1.9. LVO -56.

**INPUTS**

- `wakes` - what is to wake the machine (ACPI_WAKEF_*):
  ACPI_WAKEF_ALARM, the clock's alarm; 0 for nothing.

**RESULT**

ACPIERR_OK; ACPIERR_NOT_STARTED, the firmware's code not started;
ACPIERR_NO_WAKE, a wake this machine does not have - its fixed event
block does not report the clock's alarm, as its fixed description
says (FIX_RTC) or for want of the block, or a bit that names nothing:
nothing was changed.

**BEHAVIOR**

The clock's alarm is one of the fixed event block's events. Turned
on, its status is cleared first, so that an alarm that came before
does not count, and then its enable bit is set: from then on the
alarm raises the machine's event, and wakes the machine from a sleep
state - EnterAcpiState turns every general event off and clears every
status, and keeps the fixed events' enable bits as they are. Turned
off, its enable bit is cleared. An alarm that comes while the machine
runs is said in the log and turns the event off: the wake it was set
for is past.

The alarm itself is the clock's to set: this only has the machine
wake on it.

**CONTEXT**

- Waits: no.
- Interrupts: no - from a task.
- Locks: holds the event server off for its writes.
- Process: a Task will do.

**OWNERSHIP**

None.

**NOTES**

It is a service's to call - power.resource's SetPowerWake, which sets
the clock's alarm (battclock.resource) and turns this on - and not a
program's.

**BUGS**

The clock's alarm is the one wake there is: an event a device's
`_PRW` names is not made to wake the machine.

**SEE ALSO**

`EnterAcpiState`, `GetAcpiEvents`, power.resource's `SetPowerWake`,
battclock.resource's `WriteBattAlarm`

**EXAMPLES**

```zig
if (ab.SetAcpiWake(acpi.ACPI_WAKEF_ALARM) == acpi.ACPIERR_OK) {
    _ = ab.EnterAcpiState(acpi.ACPI_STATE_OFF);
}
```

## StartAcpi

The firmware's tables loaded, and the machine started.

**SYNOPSIS**

```zig
fn StartAcpi(ab: *AcpiBase) u32
```

**SINCE**

1.3. LVO -20.

**INPUTS**

None.

**RESULT**

ACPIERR_OK where the machine is started, by this call or by one
before it; ACPIERR_NO_TABLES where the machine has no firmware tables
of bytecode; ACPIERR_NO_MODE where it would not enter ACPI mode;
ACPIERR_NO_MEMORY where the resource had no memory for its namespace.

**BEHAVIOR**

Until this call the namespace holds the names it starts with alone,
and nothing of the firmware's has run: cold start only finds the
tables. The call loads them - the DSDT, then each SSDT and PSDT in
the root's order, the code at each table's own level run as it loads
- and says in the log what loading found. Then it starts the machine
in the order the firmware is written for: the machine in ACPI mode,
`\_PIC(1)`, `\_INI` and `\_SB._INI`, memory, the ports and PCI's
configuration space connected - the `_REG`s of the regions of PCI's
configuration space run -, each device's, processor's and thermal
zone's `_STA` and, where that says it is present, its `_INI`, in the
namespace's order, `\_SB._OSC` asked for the platform's capabilities
the system has - the cores' speed by their `_CPC` among them -, and
last each processor's `_CST` and `_CPC` read: the idle states the one
describes handed to the processor's core (platform.resource's
SetIdleStates), which rests in them from then on, and the frequencies
the other gives its levels (SetSpeedScale), after which the system sets
the core's speed. The log says what the start did, what `\_SB._OSC`
granted, and how many cores were handed idle states and a scale.

A method that ends with an error is said in the log, and the start
goes on with the next. A machine that would not enter ACPI mode has
its tables loaded and nothing of theirs run; a later call asks for
the mode again, and loads nothing twice.

**CONTEXT**

- Waits: for the firmware's methods, which may sleep, wait for the
  machine, or take seconds; for a start another task has under way.
- Interrupts: no.
- Locks: takes the namespace for itself, given up while a method
  sleeps.
- Process: a Task will do.

**OWNERSHIP**

Nothing is handed over.

**NOTES**

The firmware's methods reach the machine's hardware, and one that
goes wrong can stop the machine. `C:Acpi START` writes
ENVARC:Sys/acpi.trying before it calls this and deletes it after, so
that a start that never came back is not tried again by itself.

Each method is said in the log at the debug level before it runs,
which `C:Log LEVEL debug` keeps: the last such line of a start that
never came back names the method it stopped in.

**BUGS**

The machine's events are not heard yet: once it is in ACPI mode, what
the firmware reports through them - a button pressed, the embedded
controller's requests - waits for nobody.

**SEE ALSO**

`EvaluateAcpi`, `NextAcpiDevice`, platform.resource's `GetIdleStates`
and `GetCoreSpeed`

**EXAMPLES**

```zig
const err = ab.StartAcpi();
if (err != acpi.ACPIERR_OK) {
    // not started; the log says why
}
```
