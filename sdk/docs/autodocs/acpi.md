# acpi.resource

acpi.resource's functions: the firmware's namespace - a name found by
its path, the devices gone through, and what a device uses, read from
its resource template. A resource: no Open or Close, its first
function in the first slot. The base comes from
OpenResource("acpi.resource").

Generated from the source by `./zig build autodoc`.

## Index

- [FindAcpiNode](#findacpinode) - The name at `path` from `scope`.
- [FreeAcpiResources](#freeacpiresources) - The block GetAcpiResources answered given back.
- [GetAcpiResources](#getacpiresources) - The resources of `node`'s template, decoded.
- [NextAcpiDevice](#nextacpidevice) - The device after `old` whose identity or compatible identity is `id`.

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

The next device in the namespace's order, or null after the last.

**BEHAVIOR**

The namespace's order is the order the names were defined in, each
name followed by those inside it: `\_SB`, then its first device, the
devices inside that one, then its second device. A device is a name
that holds a Device; processors, thermal zones and power resources
are not.

Its identity is its `_HID`, and the identities it is compatible with
its `_CID`: a string, the integer the source's `EisaId ("PNP0C0C")`
makes, or a package of either. `id` is matched against each exactly,
as text, upper and lower case being different.

**CONTEXT**

- Waits: for the namespace, while a method changes it.
- Interrupts: no.
- Locks: takes the namespace, shared with other readers.
- Process: a Task will do.

**OWNERSHIP**

The node is the resource's and stays where it is for as long as the
system runs. `id` is the caller's, read during the call.

**NOTES**

Whether a device is there at all is its `_STA`'s to say, which this
call does not ask: it goes through what the firmware describes.

**BUGS**

An identity the firmware gives as a method, which answers it only when
run, is not read: the device is not found by it.

**SEE ALSO**

`FindAcpiNode`

**EXAMPLES**

```zig
var button: ?*acpi.AcpiNode = null;
while (ab.NextAcpiDevice(button, "PNP0C0C")) |found| : (button = found) {
    // a power button the firmware describes
}
```
