# ACPI

ACPI shows what a machine's firmware describes. It lists the firmware's
tables, the devices its code describes and what each device uses, the
events the code serves and the notifications it sends. It can read any of
the code's names, or run a name's method. It does all this through
acpi.resource, as `C:Acpi` does, in one window.

Its words are in the language chosen on Prefs' Region page, where there
is a catalog for that language. German is in
`LOCALE:Catalogs/deutsch/System/ACPI.catalog`, and the system's other
languages are beside it; otherwise the words are in English. What the
firmware gives - its names, its strings, the tables' letters and makers,
and numbers - is shown as the firmware gives it, in every language.

## Starting it

Double-click its icon, or type in a shell:

```
SYS:System/ACPI PAGE=DEVICES
```

- `PAGE` opens the window on a page: `TABLES`, `DEVICES`, `EVENTS` or
  `EVALUATE`. Without it the window opens on the tables.

## The top of the window

- **The line** says who made the firmware's tables, how many the list
  names, and whether their code is started. It says instead when the
  machine has no firmware tables, or no acpi.resource. It also says when
  the last start of the firmware's code did not come back. After
  **Start**, it says what the start answered.
- **Start...** starts the firmware's code the way `C:Acpi START` does,
  behind the file `ENVARC:Sys/acpi.trying`. That file is written before
  the start and deleted once the start has come back. If a start stops
  the machine, the file is left behind, and the next boot does not try
  again. Where the file is there, Start tries again the way
  `C:Acpi RETRY` does. A requester asks first, because starting the code
  runs the firmware's methods and a method can stop the machine. Once
  the code is started, Start is dimmed: there is nothing more to start.

## Tables

The firmware's tables: the root, the list of tables, and each table the
list names. Below the fixed hardware's table are the code and the
firmware's control structure it points at.
Each row gives the table's four letters, what it is, its revision, its
maker and the maker's name for it, its length, its address, and whether
its checksum holds. The tables are there whether or not the firmware's
code is started. `C:Acpi TO` saves them as files.

## Devices

The devices the firmware's code describes that are there, as a tree: a
device below the device it is in. Each row gives the device's name, what
it is, its identity (`_HID`), the identities it is compatible with
(`_CID`), its address on its bus (`_ADR`), its unit (`_UID`), and its
state by its `_STA`: on, off, or failing. An identity the firmware gives
as a number is shown as the seven characters it stands for, `PNP0A08`.

Pick a device to see its resources below the list, as its `_CRS` gives
them:

- memory, I/O ports and bus numbers, with where they are and how long;
- interrupts, with their trigger and polarity;
- DMA channels and registers;
- GPIO pins, and devices on I2C, SPI or a UART;
- pins, clocks, and a choice between sets of resources.

Reading the devices runs their methods. So the page is read when it is
first shown, again after a start, and again when the firmware says a
device came or went. Before the firmware's code is started, only the two
scopes every machine has are listed: `\_SB` for the system's devices and
`\_TZ` for its thermal zones.

## Events

The machine's events that acpi.resource serves. The fixed events are
named. A general event is listed with its number and its method (`_L19`,
`_E02`). The embedded controller's event runs the methods its answers
name (`_Qxx`). Each row also says whether the event wakes the machine,
whether it is on, and how many times it was raised since the start. The
counts are read again every second while the page is shown. Before the
firmware's code is started, there are no events, and the list says so.

Below the events are the notifications the firmware's code sends, from
the moment the window opens, newest first. Each row gives the time, the
device it is about, the value, and what the value means. Most values mean
the same for every device. From 0x80 on, the meaning depends on the
device: for a power button, 0x80 is a press, and for a thermal zone, a
change of temperature. The list keeps the last 100.

## Evaluate

Type a name's path in **Name**, such as `\_SB.PCI0._STA`, and press
Return or **Run**. The window reads what the name holds, or runs its
method, and shows the answer:

- an integer in hexadecimal and in decimal; an identity (`_HID`, `_CID`)
  as its seven characters;
- a string in quotes;
- a buffer's bytes, sixteen to a row;
- a package's values below it;
- a name by its path;
- something that is not data, such as a device or a mutex, by its kind
  and path.

**Arguments** gives a method its arguments, separated by spaces. A number
(decimal, or hexadecimal after `0x` or `$`) is passed as an integer.
Anything else is passed as a string; put a string with spaces in double
quotes: `"Windows 2015"`. A method is the firmware's own code, and one
run here may change the machine.

## See also

- `C:Acpi`: the same from a shell, and the tables saved as files.
- `C:Log`: what the start did, and why a method ended with an error.
