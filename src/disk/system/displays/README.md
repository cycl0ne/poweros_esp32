# Displays

Displays arranges and sets up the monitors: where each one stands beside
the others, which is the main display, and the mode, mirror, brightness
and colours of each. What it changes is in force at once.

## Starting it

Double-click its icon in SYS:System, or type in a shell:

```
Displays BOARD/K
```

- `BOARD` picks that board's display as the window opens, named as
  `C:Rtg` lists it. Without it, the main display is picked.

## The desk

The top of the window shows every board with a monitor on it as a box to
scale, standing where it stands for the pointer. Each is numbered - in
the order rtg.library lists them when the window opens; a display that
comes later takes the lowest number free - and named by its monitor, or
by its output or board where the monitor says nothing. The one picked
is drawn in the screen's fill colour.

Drag a display to where it stands beside the others on the desk. Let go,
it is put flush against the nearest one, with their tops, middles or
bottoms in line where they come near: the pointer goes from one display
to the next only where their edges meet. Every display stays reachable
from the main display, and the places are counted from the main
display's top left corner. The places are in force at once.

**Identify** shows each display's number on it, large, for three
seconds, so the boxes on the desk can be told apart. A board that cannot
show a picture over its screens (an overlay) shows none.

## The display picked

Press a display on the desk to pick it. Under the desk:

- **Mode**: the modes its board has, one of each size and refresh, the
  widest first. A new mode is in force at once, and a window asks for it
  to be kept: without **Keep** within fifteen seconds, the display goes
  back to the mode it had - a mode the monitor cannot show leaves it
  dark until then. Displays that stood against its right or bottom edge
  move with that edge.
- **Main display**: the display the desktop is on. Making another one the
  main display keeps every display where it stands.
- **Mirror**: the picture turned left to right, top to bottom, or both,
  for a display seen in a mirror or hung upside down. Only boards that
  can mirror offer it.
- **Brightness**: the backlight of a display that has one.
- **Colours**: the range of the colours an output sends: as the monitor
  asks, the full range, or the limited range a television expects.

## Keeping the settings

- **Save** writes the settings to `ENV:Sys/display.prefs` and
  `ENVARC:Sys/display.prefs`, so they are kept over a restart, and ends
  the program.
- **Use** writes them to `ENV:Sys/display.prefs` alone: in force until the
  machine is started again.
- **Cancel**, the close gadget and Ctrl-C put every display back as it was
  when the window opened - its mode and its place with it.

The **Edit** menu has **Last Saved**, which puts the saved settings in
force, and **Restore**, which puts back what the window found when it
opened, and stays open.

A monitor that comes or goes, and a change made elsewhere - with `C:Rtg`,
say - shows on the desk as it happens.
