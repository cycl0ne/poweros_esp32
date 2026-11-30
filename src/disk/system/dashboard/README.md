# Dashboard

Dashboard shows the machine at a glance: its processor, the machine
itself, the load over time, the memory, the temperatures and fans, the
network and the drives, each on a card of its own, drawn anew every
second.

## Starting it

Double-click its icon in SYS:System, or type in a shell:

```
Dashboard INTERVAL/K/N
```

- `INTERVAL` is how often it looks, in seconds (1; 60 at the most).

## What the window shows

- **Processor**: how busy all of its cores are together, as a ring; its
  name - or its cores by kind, where they are of more than one kind - and
  how many there are; the speed the cores ran at while they were awake,
  where they count their cycles (else the clock they run at), the power
  the package draws, where the machine counts its energy, and its
  temperature, where a sensor measures it; and a bar for each core, from
  teal at rest through blue and orange to red at its busiest.
- **System**: a picture of the machine by the kind its firmware names - a
  mini PC, a tower, a laptop, a screen with the computer in it, a tablet,
  a server, or a board for one that names none -, its maker and model,
  and in rows its board - its maker named once where the board's name
  starts with it -, its firmware and the memory put in it, as its
  firmware names them (on a PC, from its SMBIOS tables); the system's
  release, the host name and how long the machine has been up. A machine
  whose firmware names nothing shows its board's name and its chip, and
  the kernel's version.
- **Load**: how busy the processor was over the last looks, as a curve -
  two minutes at one look a second.
- **Memory**: a ring of who holds it - the system, the tasks that run,
  what tasks that have ended left behind, and what is free - with the
  amount of each beside it and all of it in the middle.
- **Temperatures**: each sensor's temperature, as a bar from cool to hot
  in the colour of its heat, with a mark where its chip runs hot; each fan
  at its speed, or at the level it is turned to. Temperatures are in
  degrees Celsius, or Fahrenheit where the locale measures so.
- **Network**: the first interface that is up - its lamp green with an
  address, yellow without one yet, red when it is not connected -, its
  address and speed, what it receives and sends now, and both over the
  last looks as curves.
- **Drives**: each file system that is running, by its volume's name, as
  a bar of how full it is - blue, orange from three quarters, red from
  nine tenths - with what is free of how much. They come in the order
  they were mounted, as the desktop shows them, the machine's own before
  the shares on other machines. Where they do not all fit, each takes
  two lines instead of three, and where even then they do not, the card
  shows them a page at a time: click "and 3 more" under them for the
  next page, and "back to the start" on the last for the first again.
  Drives are asked every ten looks, on a process of their own, so a
  share whose server is slow to answer never holds the window.

While the window is sized, the picture is shown stretched; it is drawn
anew once the sizing ends.

Its words are in the language chosen on Prefs' Region page, where there
is a catalog for that language. German is in
`LOCALE:Catalogs/deutsch/System/Dashboard.catalog`, and the system's
other languages are beside it; otherwise the words are in English.
Numbers have the locale's decimal point, and temperatures are in its
measuring system's degrees. What the firmware names - the machine, its
board, its firmware - and the names of the drives, sensors, fans and
interfaces are shown as they are given, in every language.

## Where the figures come from

The cores' load is exec's own count of each core's time in tasks, at
rest and in interrupts - exact rather than sampled. The speed and power
are platform.resource's, worked out as `C:CpuClock` does; temperatures
and fans are thermal.resource's (`C:Temperature`); the memory is exec's,
by who holds each block (`MemMap`); the interfaces are the sockets
library's (`NetLoad`); the drives answer as they do for `C:Info`; and
the machine is what `C:ShowConfig` lists.

## Ending it

The window's close gadget, Project/Quit, or Ctrl-C in the shell it was
started from.
