# expansion.library

expansion.library's functions: the board this machine is, and the parts
soldered on it. The board's ROM carries a description of it - the system
tag list (sdk/libs/expansion/systemtags.zig) - and this library hands
each part out as a BoardPart, so a module asks for its part rather than
knowing any board; a reader adds the parts the firmware describes while
the system runs, and a driver hears of them coming. A disk's driver hands it the device nodes of the
disk's partitions, which dos.library takes in once it is up. A program
finds the devices of a kind - every serial line, every block device -
by the command sets they say they speak, with their units on this
board. Open it with OpenLibrary("expansion.library", 1).

Generated from the source by `./zig build autodoc`.

## Index

- [AddBoardPart](#addboardpart) - A part a reader found while the system runs, added to the board's.
- [AddBootNode](#addbootnode) - Puts a disk's device node into the system.
- [AddPartNotify](#addpartnotify) - A task told each time a part of a kind arrives or goes.
- [BootDrive](#bootdrive) - Says which drive holds the system on the disk the firmware started from.
- [ClaimBoardPin](#claimboardpin) - Takes a part's line for its driver.
- [EnterBootNodes](#enterbootnodes) - Hands dos.library the disks' device nodes kept for it, and says which one to boot from.
- [FindBoardPart](#findboardpart) - The next part of the board after `old` whose kind and chip match.
- [IsBootPartition](#isbootpartition) - Says whether a partition is the one the firmware read the kernel from.
- [MakeDosNode](#makedosnode) - Makes a device node for a disk's partition, with what its handler is started with.
- [NoteBootDrive](#notebootdrive) - Names the drive the system is to start from.
- [ObtainDeviceUnits](#obtaindeviceunits) - Every unit of every device that speaks `speaks`, on this board.
- [ReleaseBoardPin](#releaseboardpin) - Gives back a line ClaimBoardPin took.
- [ReleaseDeviceUnits](#releasedeviceunits) - The list ObtainDeviceUnits answered, and every node on it, freed.
- [RemBoardPart](#remboardpart) - A part AddBoardPart added, taken away.
- [RemPartNotify](#rempartnotify) - A request AddPartNotify made, ended and freed.
- [SetBoardPin](#setboardpin) - Drives a part's line.
- [SystemTags](#systemtags) - The root of the system tag list.

## AddBoardPart

A part a reader found while the system runs, added to the board's.

**SYNOPSIS**

```zig
fn AddBoardPart(eb: *ExpansionBase, tags: [*]const utility.TagItem) ?*const BoardPart
```

**SINCE**

1.7. LVO -72.

**INPUTS**

- `tags` - the part's tag list, as a board writes one for a
  SYSTAG_Part: PART_Kind and every other fact about the part.

**RESULT**

The part, as FindBoardPart answers it from now on; null without
memory, or for a list without PART_Kind.

**BEHAVIOR**

The part is made as the library makes each of the board's at its
start: named by its PART_ChipName, or by its kind where it has none,
with its kind and its chip. Its unit is the lowest no part of its
kind has - after the board's own, which are numbered in the board's
order, and a unit a part taken away had is free again. FindBoardPart
answers it after the board's parts, in the order the parts were
added, at once and from every task. Every request AddPartNotify made
for its kind, or for every kind, is signalled.

**CONTEXT**

- Waits: for memory, and for the library's lock on the parts added,
  which is held only while one is added or taken away.
- Interrupts: no.
- Locks: none held on return.
- Process: a Task will do.

**OWNERSHIP**

`tags`, and whatever its items point at, stay the caller's, and are
kept for as long as the machine runs: a driver that holds the part
reads them, after RemBoardPart as well. The part is the library's,
for as long as the machine runs.

**NOTES**

A reader's call, not a driver's: the board describes the machine, a
reader adds what the firmware describes only while it runs - the
devices its code names after its start -, and a driver asks
(FindBoardPart), and hears of a part of its kind arriving
(AddPartNotify).

**BUGS**

None known.

**SEE ALSO**

`RemBoardPart`, `FindBoardPart`, `AddPartNotify`

**EXAMPLES**

```zig
// The reader's own, for as long as the machine runs.
bridge.tags = .{
    .{ .tag = st.PART_Kind, .data = st.PARTKIND_PCI },
    .{ .tag = st.PART_Chip, .data = st.CHIP_PCI_ECAM },
    .{ .tag = st.PART_Label, .data = @intFromPtr(path) },
    .{ .tag = utility.TAG_DONE, .data = 0 },
};
bridge.part = eb.AddBoardPart(&bridge.tags) orelse return;
```

## AddBootNode

Puts a disk's device node into the system.

**SYNOPSIS**

```zig
fn AddBootNode(eb: *ExpansionBase, boot_pri: i32, node: *dos.DosList) bool
```

**SINCE**

1.1. LVO -32.

**INPUTS**

- `boot_pri` - where the disk stands when the boot disk is chosen:
  the highest one is booted from, and -128 never is. A partition's
  de_BootPri if it is bootable, else -128.
- `node` - a device node from MakeDosNode, its handler named.

**RESULT**

True when the node is in: on dos's list, or kept for it. False when
there is no memory to keep it, or dos refused it - a node of that name
is there already.

**BEHAVIOR**

**dos.library up** - it opens - the node goes onto its device list at
once, with AddDosEntry, and `boot_pri` says nothing: the system has
booted.

**dos.library not up yet** - a driver at cold start - the node is kept
on expansion's list of boot nodes, highest `boot_pri` first. dos's init
takes them all with EnterBootNodes, and boots from the first of them
above -128 that it took.

Both run under the boot nodes' semaphore, as EnterBootNodes does, so a
node is never kept after dos has taken the rest.

**CONTEXT**

- Waits: for the boot nodes' semaphore, and in OpenLibrary and
  AddDosEntry.
- Interrupts: no.
- Locks: takes the boot nodes' semaphore; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

On true the node is the system's: dos's once it is on its list, which
frees it with FreeDosEntry when it is removed. On false it is the
caller's again.

**NOTES**

The handler is started the first time the device is used, not here.

**BUGS**

None known.

**SEE ALSO**

`MakeDosNode`, `EnterBootNodes`, dos.library `AddDosEntry`

**EXAMPLES**

```zig
const pri = if (pb.flags & hardblocks.PBFF_BOOTABLE != 0) pb.environment.boot_pri else -128;
if (!eb.AddBootNode(pri, node)) sys.FreeVec(node);
```

## AddPartNotify

A task told each time a part of a kind arrives or goes.

**SYNOPSIS**

```zig
fn AddPartNotify(eb: *ExpansionBase, kind: u32, task: *exec.Task, signals: u32) ?*expansion.PartNotify
```

**SINCE**

1.7. LVO -80.

**INPUTS**

- `kind` - PARTKIND_*, or PARTKIND_ANY for every kind.
- `task` - the task told.
- `signals` - the signals it is sent.

**RESULT**

The request, for RemPartNotify; null without memory.

**BEHAVIOR**

From now on, each part of `kind` AddBoardPart adds and each
RemBoardPart takes away sends `signals` to `task`. A signal says that
a part came or went, not which: the task looks with FindBoardPart, as
it looked at its start. The parts there already are not told of.

**CONTEXT**

- Waits: for memory, and for the library's lock on the parts added,
  which is held only while one is added or taken away.
- Interrupts: no.
- Locks: none held on return.
- Process: a Task will do.

**OWNERSHIP**

The request is the library's, freed by RemPartNotify, which `task`'s
owner calls before the task goes - a signal is never sent to a task
that is gone.

**NOTES**

A driver that starts before its part arrives finds nothing with
FindBoardPart: it asks here first, then looks, so that a part that
arrives between the two is not missed.

**BUGS**

None known.

**SEE ALSO**

`RemPartNotify`, `AddBoardPart`, `RemBoardPart`, `FindBoardPart`

**EXAMPLES**

```zig
const notify = eb.AddPartNotify(st.PARTKIND_PCI, sys.FindTask(null).?, arrived) orelse return;
defer eb.RemPartNotify(notify);
lookForBridges(eb);
while (sys.Wait(arrived | exec.SIGBREAKF_CTRL_C) & arrived != 0) lookForBridges(eb);
```

## BootDrive

Says which drive holds the system on the disk the firmware started from.

**SYNOPSIS**

```zig
fn BootDrive(eb: *ExpansionBase) ?[*:0]const u8
```

**SINCE**

1.5. LVO -56.

**INPUTS**

None.

**RESULT**

The drive's name, without the colon, or null when none was noted.

**BEHAVIOR**

dos.library's, as it chooses the system's disk: where the firmware
named the partition it started from (IsBootPartition with null) the
system is on that disk and nowhere else, so dos takes the drive
answered here over the boot nodes' priorities, and waits for one
while there is none.

**CONTEXT**

- Waits: for the boot nodes' semaphore.
- Interrupts: no.
- Locks: takes the boot nodes' semaphore; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The name is the library's and stays where it is; a drive noted later
with a higher boot priority is written over it, so a caller that
keeps it copies it.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`NoteBootDrive`, `IsBootPartition`, `EnterBootNodes`

**EXAMPLES**

```zig
if (eb.BootDrive()) |name| assignSystem(name);
```

## ClaimBoardPin

Takes a part's line for its driver.

**SYNOPSIS**

```zig
fn ClaimBoardPin(eb: *ExpansionBase, pin: usize, owner: [*:0]const u8) ?[*:0]const u8
```

**SINCE**

1.6. LVO -60.

**INPUTS**

- `pin` - the line, as its tag's `ti_Data` holds it
  (`BoardPin.data`).
- `owner` - who takes it, as the resources list their holders; it
  must outlive the claim.

**RESULT**

Null when the line is now the caller's. Otherwise who holds it: the
other driver's name, `NO_SUCH_PAD` for a pad the chip has not got,
`BPIN_NO_SUCH_PIN` for a pin the expander has not got, and
`BPIN_NO_EXPANDER` for a pin of an expander the board has no
expander.resource for.

**BEHAVIOR**

A pad of the chip (`BPIN_GPIO`) is taken from gpio.resource, a pin of
the expander (`BPIN_EXPANDER`) from expander.resource. A line of no
kind and one the part works itself (`BPIN_DRIVER`) are nobody's to
hold, and the answer is null; so is a pad on a machine without
gpio.resource, where nothing keeps a list of pads.

**CONTEXT**

- Waits: for the resource's list.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The line is the caller's until `ReleaseBoardPin`. The answered name
is its holder's, to print and not to keep.

**NOTES**

A driver claims every line it will drive before it drives the first,
so two drivers wired to one line meet at their claim and not at a
panel that goes dark when the other starts.

**BUGS**

None known.

**SEE ALSO**

`ReleaseBoardPin`, `SetBoardPin`, gpio.resource's `AllocGPIO`,
expander.resource's `ClaimPin`

**EXAMPLES**

```zig
const reset = rb.GetRtgTagData(st.PART_PinReset, 0, tag_list);
if (eb.ClaimBoardPin(reset, "rtg-dcs")) |holder| {
    exec.kprintf(sys, "rtg-dcs: its reset line is %s's\n", .{holder});
    return err.RTGERR_IN_USE;
}
```

## EnterBootNodes

Hands dos.library the disks' device nodes kept for it, and says which one to boot from.

**SYNOPSIS**

```zig
fn EnterBootNodes(eb: *ExpansionBase) ?*dos.DosList
```

**SINCE**

1.1. LVO -36.

**INPUTS**

None.

**RESULT**

The node to boot from: the first one taken whose boot priority is
above -128. Null when there is none, or dos.library is not up.

**BEHAVIOR**

dos.library's, called once by its init, as soon as dos is on the
library list. Every node AddBootNode kept goes onto dos's device list
with AddDosEntry, highest boot priority first, and the list is left
empty: every node added from now on goes onto dos's list at once.

A node dos refuses - one of that name is there already - is freed.

**CONTEXT**

- Waits: for the boot nodes' semaphore, and in OpenLibrary and
  AddDosEntry.
- Interrupts: no.
- Locks: takes the boot nodes' semaphore; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

The nodes become dos's; the one answered is on dos's list.

**NOTES**

Without dos.library up it does nothing, and the nodes stay kept.

**BUGS**

None known.

**SEE ALSO**

`AddBootNode`, `MakeDosNode`

**EXAMPLES**

```zig
const boot = eb.EnterBootNodes() orelse return;
// boot.name is the system disk: SYS: goes there.
```

## FindBoardPart

The next part of the board after `old` whose kind and chip match.

**SYNOPSIS**

```zig
fn FindBoardPart(eb: *ExpansionBase, old: ?*const BoardPart, kind: u32, chip: u32) ?*const BoardPart
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `old` - the part to go on from, as this call gave it - one taken away
  since as well; null starts at the board's first part.
- `kind` - PARTKIND_*, or PARTKIND_ANY for every kind.
- `chip` - CHIP_*, or CHIP_ANY for every chip.

**RESULT**

The part, or null when there is no further one.

**BEHAVIOR**

The board's parts come first, in the order the board lists them, so
the first I2C bus found is unit 0; then the parts AddBoardPart added,
in the order they came, without those RemBoardPart took away. Passing
each answer back as `old` walks every match; a walk that goes on from
a part taken away meanwhile goes on from where that part was.

**CONTEXT**

- Waits: no. - Interrupts: yes; nothing is locked.
- Locks: none needed: the board's parts are made once, at the library's
  init, and never change; a part added is whole before it can be found,
  and one taken away stays where it was.
- Process: a Task will do.

**OWNERSHIP**

The library's, for as long as the machine runs - one taken away as
well. The caller reads it and never changes it.

**NOTES**

A part's facts are in its tags: `ub.GetTagData(PART_Address, 0,
part.tags)`. A part that is added after the caller looked is not among
what it found: a driver whose part can come later asks to be told
(AddPartNotify).

**BUGS**

An `old` that is not one of the library's parts starts at the first.

**SEE ALSO**

`SystemTags`, `AddBoardPart`, `AddPartNotify`,
sdk/libs/expansion/systemtags.zig

**EXAMPLES**

```zig
const slot = eb.FindBoardPart(null, st.PARTKIND_SDSLOT, st.CHIP_ANY) orelse return null;
const clock = BoardPin.of(ub.GetTagData(st.PART_PinClock, 0, slot.tags));
```

## IsBootPartition

Says whether a partition is the one the firmware read the kernel from.

**SYNOPSIS**

```zig
fn IsBootPartition(eb: *ExpansionBase, guid: ?*const [16]u8) bool
```

**SINCE**

1.5. LVO -48.

**INPUTS**

- `guid` - a partition's identifier, the sixteen bytes as they stand
  in its disk's table (a GPT entry's unique identifier); null asks
  whether the firmware named a partition at all.

**RESULT**

True when the firmware named the partition it started this system
from (`SYSTAG_BootStart`'s `guid`) and `guid` is that one - or, for
null, when it named one.

**BEHAVIOR**

A disk's driver asks this of each partition in the disk's table: the
disk that holds this partition is the one the system belongs on, and
the driver then names the system's drive on it with NoteBootDrive.
An identifier of all zeroes names no partition, so a machine whose
firmware says nothing answers false to everything.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

Nothing changes hands.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`NoteBootDrive`, `BootDrive`, `SystemTags`

**EXAMPLES**

```zig
for (entries) |entry| {
    if (eb.IsBootPartition(&entry.unique_guid)) boot_disk = true;
}
```

## MakeDosNode

Makes a device node for a disk's partition, with what its handler is started with.

**SYNOPSIS**

```zig
fn MakeDosNode(eb: *ExpansionBase, dos_name: [*:0]const u8,
    device_name: [*:0]const u8, unit: u32, flags: u32,
    environ: *const dos.DosEnvec) ?*dos.DosList
```

**SINCE**

1.1. LVO -28.

**INPUTS**

- `dos_name` - the device's name, without the colon: `DH0`.
- `device_name` - the exec device its handler opens: `flash.device`.
- `unit` - the unit, for OpenDevice.
- `flags` - OpenDevice's flags.
- `environ` - the partition's geometry and file system parameters, as
  its PartitionBlock holds them. Copied.

**RESULT**

The node, or null when there is no memory.

**BEHAVIOR**

A DLT_DEVICE node whose `startup` is a FileSysStartupMsg naming the
device, the unit and the flags, with a copy of `environ` as its
environment. The node, the message, the copy and both names are one
allocation, so nothing in it points outside it. The handler gets a 16
KiB stack and priority 5; which handler it is the caller names in
`misc.handler.handler` before AddBootNode.

It needs no dos.library, which is what it is for: a disk's driver
starts before dos does.

**CONTEXT**

- Waits: no, but AllocVec may run the low-memory handlers.
- Interrupts: no.
- Locks: none taken; no spinlock may be held: it allocates.
- Process: a Task will do.

**OWNERSHIP**

The caller's until AddBootNode takes it. One AllocVec: FreeVec frees all
of it, and so does dos.library's FreeDosEntry.

**NOTES**

dos.library's MakeDosEntry makes a bare node, named and nothing more;
this one carries what a file system's handler is started with.

**BUGS**

None known.

**SEE ALSO**

`AddBootNode`, dos.library `MakeDosEntry`, sdk/libs/dos/filehandler.zig

**EXAMPLES**

```zig
const node = eb.MakeDosNode("DH0", "flash.device", 0, 0, &pb.environment) orelse return;
node.misc.handler.handler = "flashfs-handler";
if (!eb.AddBootNode(pb.environment.boot_pri, node)) sys.FreeVec(node);
```

## NoteBootDrive

Names the drive the system is to start from.

**SYNOPSIS**

```zig
fn NoteBootDrive(eb: *ExpansionBase, name: [*:0]const u8, boot_pri: i32) void
```

**SINCE**

1.5. LVO -52.

**INPUTS**

- `name` - the drive's name, as its device node has it, without the
  colon.
- `boot_pri` - the partition's boot priority (de_BootPri).

**RESULT**

Nothing.

**BEHAVIOR**

Called by a disk's driver for each bootable partition it has given a
device node, on the disk that holds the partition the firmware
started from (IsBootPartition). The name is copied; of several, the
one with the highest boot priority is kept, and the first of equals.
dos.library asks for it with BootDrive when it chooses the system's
disk, and waits for it where the firmware named a partition and no
drive is noted yet - a disk on a bus that is found only after
dos.library is up.

**CONTEXT**

- Waits: for the boot nodes' semaphore.
- Interrupts: no.
- Locks: takes the boot nodes' semaphore; no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

`name` stays the caller's.

**NOTES**

A name longer than a drive's may be is not kept.

**BUGS**

None known.

**SEE ALSO**

`IsBootPartition`, `BootDrive`, `AddBootNode`

**EXAMPLES**

```zig
if (boot_disk and bootable) eb.NoteBootDrive(node.name, pb.environment.boot_pri);
```

## ObtainDeviceUnits

Every unit of every device that speaks `speaks`, on this board.

**SYNOPSIS**

```zig
fn ObtainDeviceUnits(eb: *ExpansionBase, speaks: u32, tags: ?[*]const utility.TagItem) ?*exec.List
```

**SINCE**

1.2. LVO -40.

**INPUTS**

- `speaks` - the command set asked for, DEVIF_*
  (sdk/libs/expansion/devices.zig); 0 for every device that says what
  it speaks.
- `tags` - none are read yet: null.

**RESULT**

A list of `DeviceUnit` nodes, one per unit - empty when there is none -
to be given back with ReleaseDeviceUnits; null without the memory for
it.

**BEHAVIOR**

A device is listed when its ROM tag is a `ResidentDevice` (RTF_DEVICEINFO)
that names `speaks` among its command sets: the ROM's devices, read
where their tags are, and the files in DEVS: and its drawers - all but
`handlers` - read for their tag from the file's bytes. Nothing is
opened, loaded or started to find out. A device both in the ROM and in
DEVS: is listed once, the higher version and revision.

Its units: with a part kind (`unit_part`), one per part of that kind
and chip (`unit_chip`) on the board, numbered by the part's
PART_BusUnit - or the part's place among its kind - and labelled by its
PART_Label; without, units 0 to `units` - 1, labelled by the device's
own labels. A device whose units come and go - a connection each -
counts none, and is not listed. A node's
`node.name` is what OpenDevice takes: the ROM device's name, or the
path under DEVS: of a file ("usb/acm.device"). The devices come by
name, each one's units in order.

**CONTEXT**

- Waits: yes, for the files it reads, and for memory.
- Interrupts: no.
- Locks: none taken.
- Process: needed for DEVS:; called from a Task, it lists the ROM's
  devices alone.

**OWNERSHIP**

The list and its nodes are the caller's until ReleaseDeviceUnits; the
nodes are a snapshot, and a device added or removed later is not in
them.

**NOTES**

It reads every file in DEVS: and its drawers each time: ask once and
keep the answer for as long as it is needed. A unit listed is one the
board has; whether it is free is the device's to say when it is
opened.

**BUGS**

At most 48 devices are listed, with 32 units each and labels for the
first eight counted ones. A unit that comes and goes while the system
runs - a USB adapter - is listed by the parts the board was built
with, not by what is plugged in.

**SEE ALSO**

`ReleaseDeviceUnits`, `FindBoardPart`, sdk/libs/expansion/devices.zig

**EXAMPLES**

```zig
const list = eb.ObtainDeviceUnits(devices.DEVIF_SERIAL, null) orelse return;
defer eb.ReleaseDeviceUnits(list);
var it = list.iterator();
while (it.next()) |node| {
    const unit: *const devices.DeviceUnit = @ptrCast(@alignCast(node));
    _ = Printf(dl, "%s %lu\n", .{ unit.node.name.?, unit.unit });
}
```

## ReleaseBoardPin

Gives back a line ClaimBoardPin took.

**SYNOPSIS**

```zig
fn ReleaseBoardPin(eb: *ExpansionBase, pin: usize) void
```

**SINCE**

1.6. LVO -64.

**INPUTS**

- `pin` - the line, as it was claimed.

**RESULT**

None.

**BEHAVIOR**

A pad goes back to gpio.resource, a pin of the expander to
expander.resource. The line keeps the level and the direction it had:
a driver that wants it left low or as an input sets that first. A
line of no kind and one the part works itself have nothing to give
back.

**CONTEXT**

- Waits: for the resource's list.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Only a line the caller claimed: the resources do not check who gives
one back.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`ClaimBoardPin`, `SetBoardPin`

**EXAMPLES**

```zig
eb.ReleaseBoardPin(panel.reset_pin.data());
```

## ReleaseDeviceUnits

The list ObtainDeviceUnits answered, and every node on it, freed.

**SYNOPSIS**

```zig
fn ReleaseDeviceUnits(eb: *ExpansionBase, list: ?*exec.List) void
```

**SINCE**

1.2. LVO -44.

**INPUTS**

- `list` - what ObtainDeviceUnits answered; null does nothing.

**RESULT**

None.

**BEHAVIOR**

Each node is freed, then the list. The names and labels the nodes
pointed at go with them.

**CONTEXT**

- Waits: no.
- Interrupts: no.
- Locks: none taken.
- Process: a Task will do.

**OWNERSHIP**

The list and its nodes are gone; nothing read from them may be used
after.

**NOTES**

A node taken off the list by the caller is the caller's to FreeVec.

**BUGS**

None known.

**SEE ALSO**

`ObtainDeviceUnits`

**EXAMPLES**

```zig
const list = eb.ObtainDeviceUnits(devices.DEVIF_BLOCK, null) orelse return;
defer eb.ReleaseDeviceUnits(list);
```

## RemBoardPart

A part AddBoardPart added, taken away.

**SYNOPSIS**

```zig
fn RemBoardPart(eb: *ExpansionBase, part: ?*const BoardPart) bool
```

**SINCE**

1.7. LVO -76.

**INPUTS**

- `part` - the part, as AddBoardPart answered it; null does nothing.

**RESULT**

True where it was taken away; false for a part the board has, one
taken away already, and anything AddBoardPart did not answer.

**BEHAVIOR**

FindBoardPart answers the part no more, and a search that goes on
from it goes on from where it was. The part itself stays as it was,
its tags with it: a driver still holding it reads the facts it read
before. Its unit is free for the next part of its kind. Every request
AddPartNotify made for its kind, or for every kind, is signalled.

**CONTEXT**

- Waits: for the library's lock on the parts added, which is held
  only while one is added or taken away.
- Interrupts: no.
- Locks: none held on return.
- Process: a Task will do.

**OWNERSHIP**

The part stays the library's and its tag list the caller's, both for
as long as the machine runs (AddBoardPart): a caller whose part comes
back hands the same list to AddBoardPart again.

**NOTES**

The board's own parts are there for as long as the machine runs. A
driver of a part that can go away asks to be told (AddPartNotify) and
looks for its part again when it is: one that is gone is not found.

**BUGS**

None known.

**SEE ALSO**

`AddBoardPart`, `AddPartNotify`

**EXAMPLES**

```zig
if (eb.RemBoardPart(bridge.part)) bridge.part = null;
```

## RemPartNotify

A request AddPartNotify made, ended and freed.

**SYNOPSIS**

```zig
fn RemPartNotify(eb: *ExpansionBase, notify: ?*expansion.PartNotify) void
```

**SINCE**

1.7. LVO -84.

**INPUTS**

- `notify` - the request, as AddPartNotify answered it; null does
  nothing.

**RESULT**

None.

**BEHAVIOR**

The request's task is sent nothing from now on, and the request is
freed. A signal sent before the call may still be pending.

**CONTEXT**

- Waits: for the library's lock on the parts added, which is held
  only while one is added or taken away.
- Interrupts: no.
- Locks: none held on return.
- Process: a Task will do.

**OWNERSHIP**

`notify` is gone on return.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`AddPartNotify`

**EXAMPLES**

```zig
eb.RemPartNotify(notify);
```

## SetBoardPin

Drives a part's line.

**SYNOPSIS**

```zig
fn SetBoardPin(eb: *ExpansionBase, pin: usize, asserted: bool) bool
```

**SINCE**

1.6. LVO -68.

**INPUTS**

- `pin` - the line, as its tag's `ti_Data` holds it
  (`BoardPin.data`).
- `asserted` - true for the level the line is asserted at - low for
  one that is asserted low - false for the other.

**RESULT**

True when the line was driven. False for a line of no kind and one
the part works itself (`BPIN_DRIVER`), which its driver drives its own
way; for a pin of an expander the board has no expander.resource for,
or that does not answer; and for a pad on a chip whose pads this does
not drive.

**BEHAVIOR**

A pad of the chip is taken onto the GPIO matrix, its output from the
GPIO's own register, its level written and then its driver switched
on, so it never drives the other level first. A pin of the expander
is set by expander.resource, which makes it an output the same way.
The call does not claim the line: a driver claims it first
(`ClaimBoardPin`).

**CONTEXT**

- Waits: for a pin of the expander, while it is sent over I2C.
- Interrupts: no.
- Locks: no spinlock may be held.
- Process: a Task will do.

**OWNERSHIP**

Nothing is allocated.

**NOTES**

A false answer for a line that is wired says the driver must reach
the part another way: a panel without a reset line is reset by its
own command.

**BUGS**

The pads of the ESP32-S3 and the ESP32-P4 are driven; on the other
chips a pad answers false.

**SEE ALSO**

`ClaimBoardPin`, `ReleaseBoardPin`, expander.resource's `SetPin`

**EXAMPLES**

```zig
if (eb.SetBoardPin(reset, true)) {
    rb.RtgDelay(10 * 1000);
    _ = eb.SetBoardPin(reset, false);
} else {
    _ = rb.TxParam(io, SWRESET, null, 0);
}
```

## SystemTags

The root of the system tag list.

**SYNOPSIS**

```zig
fn SystemTags(eb: *ExpansionBase) [*]const utility.TagItem
```

**SINCE**

1.0. LVO -24.

**INPUTS**

None.

**RESULT**

The list: SYSTAG_Name, the memory, SYSTAG_Console, and a SYSTAG_Part per
part. Never null - a ROM with no system tag list answers an empty one.

**BEHAVIOR**

It is the list as the board wrote it; the parts in it are the same
ones FindBoardPart hands out as BoardParts.

**CONTEXT**

- Waits: no. - Interrupts: yes. - Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The ROM's; it lives as long as the machine does.

**NOTES**

Read it with utility.library's tag calls: an unknown tag is passed over.

**BUGS**

None known.

**SEE ALSO**

`FindBoardPart`, sdk/libs/expansion/systemtags.zig

**EXAMPLES**

```zig
const name: [*:0]const u8 = @ptrFromInt(ub.GetTagData(st.SYSTAG_Name, @intFromPtr("?"), eb.SystemTags()));
```
