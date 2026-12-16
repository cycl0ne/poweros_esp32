# Intuition

intuition.library is how a program shows itself: the screens on a
display, the windows on a screen, the gadgets in a window, the menus in a
screen's bar and the requesters that ask a question. It is in the ROM.
Gadgets, images and windows of gadgets are objects, all made and worked
with one set of calls. This guide is how those parts work together. Every
call is in the [reference](../autodocs/intuition.md); how things look is
the [styles guide](styles.md).

The smallest programs are in [Writing programs](programs.md): a window
drawn into ([Hello, world - in a window](programs.md#hello-world---in-a-window))
and a window of buttons ([Buttons in a window](programs.md#buttons-in-a-window)).
This guide builds on them.

## Opening it

```zig
const sdk = @import("sdk");
const intuition = sdk.intuition;
const sc = intuition.screens;
const wn = intuition.windows;
const gc = intuition.gadgetclass;
const lg = intuition.layoutgclass;
const wc = intuition.windowclass;
const icc = intuition.icclass;
const mn = intuition.menus;
const classusr = intuition.classusr;
const Object = intuition.Object;
const TagItem = sdk.utility.TagItem;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;

const int_lib = sys.OpenLibrary(intuition.INTUITIONNAME, 0) orelse return dos.RETURN_FAIL;
defer sys.CloseLibrary(int_lib);
const ib: *IntuitionBase = @ptrCast(int_lib);
```

The calls are methods of `IntuitionBase`; the structures, tags and
constants are in `sdk.intuition`, a file per part in
`sdk/libs/intuition/`. Most calls take a tag list ending in an empty
`.{}`. A tag's data is a `usize`: a pointer goes in by `@intFromPtr`, a
negative number by its bits (`@bitCast(@as(isize, -20))`). The examples
also use `sys`, `dl` (dos.library), `gb` (graphics.library) and `lb`
(layers.library, `sdk.layers.LAYERSNAME`), each opened by its name as
intuition.library is.

## Screens

A screen is a display's picture: as big as the display, in a buffer of
its own, with a title bar, a font, a set of pens and a
[style](styles.md) that everything on it is drawn in. Several can be
open on one display, as many as its memory holds; the display shows the
one in front (`ScreenToFront`, `ScreenToBack`), and that one can be
pulled down by its bar to show the one behind. Two keys are the
screens' and never reach a window: the left command key with M sends
the front screen of the display the pointer is on to the back - with
Shift as well, to the next monitor - and with N brings the Workbench
screen to the front.

Each monitor is a display of its own, one of rtg.library's boards
(`C:Rtg` lists them). A screen opens on the board `SA_Board` names, or
`SA_BoardName` by its name (`"amd.0"`), else on the display the
pointer is on. The first screen on a board puts it in the mode
`SA_BoardMode` asks for - one of the board's, as `GetBoardModes`
numbers them - else in the one its settings line names, else the board
stays in its mode; a board that shows nothing yet is lit in the mode
its monitor prefers. Every later screen there opens in the board's
mode, at its size. A board that is not there, or has gone, answers
`OSERR_NOMONITOR`, and a mode it has not got `OSERR_UNKNOWNMODE`.
Each display shows its own front screen: a screen pulled down, brought
forward or covered by an alert on one display leaves the others as
they are. `GetScreenAttrs` answers a screen's board, its name and its
mode.

Once a screen is up, every monitor shows one. A monitor no screen is
on is shown a plain screen of intuition's own: no bar, nothing on it,
the screen pens' background, in the mode a first screen there would
take, on the picture the board already has. It keeps the monitor lit
and makes its display a place on the desk, where the pointer can go
and screens can be moved to. It stays behind every screen that comes
there - one opened there, even with `SA_Behind`, or moved there, comes
in front of it, in the board's mode and a buffer of its own, and
`ScreenToBack` leaves a screen alone on its monitor in front - and
shows again when they leave. A screen that asks for another mode
(`SA_BoardMode`) is the board's first instead: the plain screen gives
way, and comes back once the monitor is left with no screen. A
monitor left with none - its last screen closed or moved away - is
shown one by intuition's task a moment later. `FrontScreen` answers
it where it is all its monitor shows; `CloseScreen` and `ScreenToBoard`
refuse it, and it goes with its board.

The displays stand on one desk. Each stands where its board's settings
line places it - `PLACE=x,y`, its top left in pixels: `Rtg amd.2 SET
PLACE=0,1440` puts it below a 2560x1440 display at 0,0. Where the line
names no place, the first display `C:Rtg` lists - the main one - stands
at 0,0, and each other one right of the display that ends furthest
right, in the order `C:Rtg` lists them, its top in line with that one's.
A display with no screen on it, or no monitor, is not on the desk. `GetDeskPlace(board, &place)`
answers where a board's display stands and its size, as `C:Rtg` lists
it. The pointer is on one display at a
time. Moved past an edge where another display's edge meets it, it goes
on there, as far as it went; elsewhere it stops at the edge. While a
mouse button is held, or a picture is dragged, it stays on its display:
what is held - a window, a gadget - is that display's. A screen dragged
by its bar is the exception: it goes with the pointer past the edge,
onto the other display, and the drag goes on there.
The display the pointer is on is where a press, the menu button and the
screen keys go, what `FrontScreen` and an alert stand for, and where a
screen opened on no named board opens. A screen on another display has
the pointer counted across the desk: its `SA_MouseX`, and a window's
`MouseX` in the messages it gets, are as far off the screen's edge as
the pointer stands from it.

A program moves a screen to another monitor with
`ScreenToBoard(screen, board)`. The screen is made again in the size of
the screens on that board's display - one mode a board - and comes up
in front there, its top at the display's top; a board with no screen
on it is lit as for a screen opening there. Everything on the screen
comes along, and every RastPort on it - its own, as `SA_RastPort`
answers it, and each window's - goes on drawing on the new display.
Its windows are laid out for the new size: an edge of a window on the
screen's edge stays on it - the top edge counting as on it down to the
bar - so a backdrop spans the new screen and a window along the bottom
stays at the bottom, and a window on neither edge of a side keeps its
middle where it was, as the new size is to the old. Each is then kept
on the screen and within its limits, and its program told as for any
size or move (`IDCMP_NEWSIZE`, `IDCMP_CHANGEWINDOW`); a largest size
that was the old screen's is the new screen's, and a window spanning a
side may become as small as the new span there. The display it left
shows the screen behind it, or goes black. A screen goes only to a
display in its own pixel format, and not while a menu is up or the
pointer holds something of it. A buffer of its own from
`AllocScreenBuffer` is made again after a move: one of the old size is
not shown, and one made with `SB_SCREEN_BITMAP` stands for the screen's
own buffer wherever that is.

The user moves one by hand in two ways, each as `ScreenToBoard` moves
it. Its bar dragged past an edge of its display where another display
meets it takes it over there, in front, and the drag goes on. The left
command key with Shift and M sends the front screen of the display the
pointer is on to the next monitor, in the order `C:Rtg` lists the
boards and round to the first after the last, passing over a display
it cannot go to; the pointer goes with it, as far across and down the
screen as it was, so the key pressed again sends the same screen on.

Each display keeps its screens as the boards change - a mode set on
its board, a monitor that comes or goes: a board whose monitor is away
keeps them, unseen and off the desk, until a monitor is there again.
Two changes move screens, to the first board, the machine's display:
a board that is gone gives its screens to it, and when another board is
made the first (`C:Rtg <board> SET FIRST=YES`), the screens of the one
that was first go with it - the desktop goes with the machine's
display. Where the first board has screens already, it keeps its mode,
and each screen that comes is made again in its size, as
`ScreenToBoard` makes one; where it has none, it is put in the mode
nearest the front one of them, and they keep their size.

A display put in a mode of another size under its screens - a monitor
that came without their mode, a board that took screens over in a size
it has no mode for - shows each screen scaled to its width, the same
both ways, on a display that scales, until the screen's program opens
it again; one pulled down stays as far down the display as it was. The pointer moves
over the whole display and lands on such a screen where the display
shows it: `SA_MouseX` and `SA_MouseY`, a window's `MouseX` and
`MouseY`, and every click are in the screen's own pixels, wherever the
display shows them.

A board's settings line that names another mode - `Rtg amd.0 SET
MODE=2560x1440`, the settings loaded again, another monitor on the
output with a line of its own - puts its display in that mode at once:
every screen there is made again in the new size, its windows laid out
for it, as `ScreenToBoard` makes one, and none is shown scaled. A line
that names a mode the board has not got leaves the display as it is;
one that names no mode any more puts it in the mode its monitor
prefers. A screen that asked for a mode of its own (`SA_BoardMode`)
keeps it until the line names another.

A program opens its windows on the default public screen - the
Workbench screen, unless `SetDefaultPubScreen` named another.
`LockPubScreen(null)` finds it, opening it the first time, and keeps it
open until `UnlockPubScreen`. A window opened on it keeps it open by
itself, so the lock is needed while the program reads the screen and
opens its window:

```zig
const screen = ib.LockPubScreen(null) orelse return dos.RETURN_FAIL; // no display
defer ib.UnlockPubScreen(null, screen);
```

A public screen opened without `SA_Title` is called by its public name
in its bar. `C:PubScreen NAME,BOARD/K,MODE/K,CLOSE/S` opens one from
the Shell on a monitor - `BOARD` as `C:Rtg` lists it, else the one the
pointer is on - so windows can be opened there by its name. It is an
ordinary screen with a title bar for their menus, and stays open after
the command has ended. `MODE` is one of the board's modes by its name or
number as `Rtg <board> MODES` lists them; a monitor with screens on it
keeps its mode, and the command says so. `CLOSE` is refused while a
window is on the screen or a program holds it locked; with no name the
command lists the public screens, their boards and sizes, how many
programs hold each, and which is the default.

```
PubScreen Second BOARD=fw.0
NewShell "CON:20/-1/640/400/Shell/SCREEN Second"
PubScreen                        ; each public screen and its board
PubScreen Second CLOSE           ; once the Shell there has ended
```

A screen is opaque: `GetScreenAttrs` reads it, each tag's data a
`*usize` the value is written to - `SA_Width`, `SA_Height`,
`SA_BarHeight`, `SA_Font` (its bar's and menus' font), and
`SA_WBorTop`, `SA_WBorLeft`, `SA_WBorRight` and `SA_WBorBottom`, the
borders a window on it gets, for sizing a window before it is opened.

### Pens and the DrawInfo

Everything on a screen is drawn in its pens, each named for what it is
for. A pen is a colour, `0xAARRGGBB`, never an index into a palette.
`GetScreenDrawInfo` hands out the screen's own DrawInfo - the pens, the
font and the depth, read only - and `FreeScreenDrawInfo` gives it back:

```zig
const dri = ib.GetScreenDrawInfo(screen);
defer ib.FreeScreenDrawInfo(screen, dri);
const ink = dri.pens[sc.TEXTPEN];
const paper = dri.pens[sc.BACKGROUNDPEN];
```

| Pen | For |
|---|---|
| `TEXTPEN`, `BACKGROUNDPEN` | text, and the ground it is on |
| `SHINEPEN`, `SHADOWPEN` | the light and the dark edge of something raised |
| `FILLPEN`, `FILLTEXTPEN` | an active window's border or a selected gadget, and text over it |
| `HIGHLIGHTTEXTPEN` | text that stands out |
| `DIMTEXTPEN` | text that says less - an album under its title, a hint under a field; unless a colour is given, mixed from `TEXTPEN` and `BACKGROUNDPEN` (`sc.dimText`), so it follows them |
| `BARDETAILPEN`, `BARBLOCKPEN`, `BARTRIMPEN` | the title bar and the menus: text, fill, the line under the bar |
| `DETAILPEN`, `BLOCKPEN` | what a window's own two pens default to |

A program that draws in these pens looks like the screen it is on, and
stays so: when the pens change ([the screens' pens](styles.md#the-screens-pens)),
every window that listens is told `IDCMP_NEWPREFS`, reads them again and
draws.

### A screen of its own

`OpenScreenTagList` opens a screen with a look of its own (`SA_Pens`,
`SA_Style`, `SA_LikeWorkbench`), or one a program draws every pixel of
(`SA_Quiet`); `SA_ErrorCode` says why it could not be opened.
`SA_PubName` makes it public, but private until
`PubScreenStatus(screen, 0)` lets visitors in, and `CloseScreen` answers
false while a visitor - a lock or a window - remains.

### A screen's pixels

`AllocScreenBuffer(screen, SB_SCREEN_BITMAP)` hands out the screen's own
buffer rather than making another: its `bitmap` has the pixels, their
pitch and their form (`rtg.PixelFormat`), and `FreeScreenBuffer` lets it
go. Read the screen locked, and copy what is wanted at once - the
screen goes on being drawn in. The pointer is not in it: the display
lays it over.

`C:ScreenDump TO/A,SCREEN/K,DELAY/K/N,QUIET/S` saves a public screen
this way - the default one unless named - as a PNG, which png.datatype
writes (see [Pictures](datatypes.md#pictures)); DELAY waits that many
seconds first.

```
ScreenDump RAM:desktop.png
ScreenDump SD0:player.png DELAY 5
Type RAM:desktop.png HEX        ; the file over the console, as hex
```

## Windows

A window is a layer of its screen with a border intuition draws - a
frame, a title bar and the border gadgets it asked for - and, when it
asks, a message port it is heard through. A program has one of two
kinds: a window opened from tags with `OpenWindowTagList`, which the
program draws in and reads the messages of, or a
[window object](#a-window-object) that opens a window round a layout of
gadgets and hands its messages over as words.

### A window from tags

| Tags | |
|---|---|
| `WA_Left`, `WA_Top`, `WA_Width`, `WA_Height` | where and how big, border included |
| `WA_InnerWidth`, `WA_InnerHeight` | how big inside the border, in place of the size |
| `WA_Position` | `WPOS_CENTERSCREEN` or `WPOS_CENTERMOUSE`, in place of a place |
| `WA_MinWidth`, `WA_MinHeight`, `WA_MaxWidth`, `WA_MaxHeight` | how far it may be sized |
| `WA_PubScreen`, `WA_PubScreenName`, `WA_CustomScreen` | the screen; the default public one without any |
| `WA_Title`, `WA_ScreenTitle` | its title, not copied, and the screen bar's while it is active |
| `WA_CloseGadget`, `WA_DragBar`, `WA_DepthGadget`, `WA_SizeGadget` | its border gadgets |
| `WA_HideGadget` | false keeps the hide gadget off a window that would rather not be put away |
| `WA_Activate` | made the active window as it opens |
| `WA_SimpleRefresh`, `WA_GimmeZeroZero`, `WA_Borderless`, `WA_Backdrop` | what kind of window |
| `WA_StayInFront` | in front of every ordinary window, as a dock is |
| `WA_IDCMP` | the messages it sends; without it, no port |
| `WA_UserPort` | a port of the program's own its messages go to, shared with its other windows |
| `WA_Gadgets` | gadgets, linked with `GA_Previous`, added and drawn as it opens |

A window is opaque too, read with `GetWindowAttrs` and the same tags, and
a few that are read only: `WA_RastPort`, `WA_Layer`, `WA_UserPort`,
`WA_Screen`, `WA_Active`, `WA_Task`, `WA_Hidden`, and the border's widths
`WA_BorderLeft`, `WA_BorderTop`, `WA_BorderRight` and `WA_BorderBottom`.
`SetWindowTitles` changes the title (`wn.TITLE_UNCHANGED` leaves one as
it is); `ChangeWindowBox`, `MoveWindow`, `SizeWindow`, `WindowLimits`,
`ZipWindow`, `WindowToFront` and `ActivateWindow` move, size and order
it; `SetWindowPointerA` with `WA_BusyPointer` shows the busy pointer
while the program works at length, and `WA_PointerDelay` keeps it from
showing for work that ends at once. `WA_PointerType` (since 1.124) gives
the window one of the system's pointers by name in place of its own -
`wn.POINTERTYPE_TEXT` the I-beam, `LINK` the hand, `CROSSHAIR`, `MOVE`,
`NOTALLOWED`, `GRAB`, `ZOOMIN`, the arrows that size (`EWRESIZE`,
`NWSERESIZE`, ...), the arrow with a question mark (`HELP`) or a plus
(`COPY`): every one CSS's `cursor` names. When the active window closes, the
window on its screen that was active before it is active again - a
program's window when its requester goes, the desktop when a program it
started ends.

The windows of a screen are in ranks, from the back: backdrop windows,
the ordinary ones, the windows that stay in front (`WA_StayInFront`),
and the on-screen keyboard. A window opens, comes to the front
(`WindowToFront`, its depth gadget) and goes to the back among those of
its own rank: an ordinary window opened or brought forward goes behind a
dock, and a dock sent to the back goes behind the other docks only.
`MoveWindowInFrontOf` does not mix ranks, and a depth gadget counts only
the windows of its own rank as covering it. Menus and a gadget's list
popped up come in front of every rank.

A window is the task's that opened it, and closed with `CloseWindow` by
that task. One still open when the task ends - its code returned, it
was removed, or it was killed - is closed then, through an end hook
intuition puts on the task, with a line on the system log naming the
task. A window opened between `BeginSystemMemory` and `EndSystemMemory`
is the system's and stays.

So a window can close under anyone else who draws into it - a library
showing pictures in it from a task of its own, as facet.library's window
surfaces do. Such a one keeps the window's number (`WA_Number`, given to
no other window while the machine runs) rather than the window, and
before each use finds it with `FindWindowNumber` under `LockIBase`, takes
its layer, and lets the screens go: a window that has closed is not
found, where a pointer kept would by then be another window's memory.

What a screen's pixels are - 32 bits in either order, 565, ... - is read
from it with `SA_PixelFormat`, or from a window on it with
`WA_PixelFormat`: an `rtg.bitmaps.PixelFormat`, the same for each of the
screen's buffers and for as long as it is open, as PowerOS changes no
display's depth while it runs. A program or a library drawing into
pictures of its own and copying them into a window as they are makes
them in it.

The gadgets in a title bar are as tall as the bar, which follows the
screen's font, and narrow: the close gadget 15 columns for every 11 rows,
the depth and zoom gadgets 18, a screen's depth gadget 17. With
`IPREFS_WideGadgets` set - `WIDEGADGETS=YES` in `intuition.prefs`, "Wide
title bar gadgets" in `SYS:Programs/Prefs` - they are a third wider: 20,
24 and 23. Every screen and window open takes the change at once; the
sizing gadget keeps its shape either way.

On a screen whose windows are composed - the 64-bit machines, each window
in a picture of its own - a window with a border that is not a backdrop
has round corners, casts a soft shadow on what is behind it, and fades in
as it opens and out as it closes. `IPREFS_WindowCorners` is the corners'
radius in pixels (6, up to 16), `IPREFS_WindowShadow` how far the shadow
reaches (12, up to 32), `IPREFS_WindowFade` how long a fade takes in
milliseconds (160, up to 1000); 0 turns each off. They are `CORNERS=6
SHADOW=12 FADE=160` in `intuition.prefs`, and the "Round window corners",
"Window shadows" and "Windows fade in and out" boxes in
`SYS:Programs/Prefs`. Corners and shadows change on every window open at
once; a fade, on the next window that opens or closes. A window closed is
gone for its program at once - CloseWindow returns, its memory is given
back - and only its picture fades, which nothing points at. A borderless
window and a backdrop have none of it: they are the shape their program
draws. The layers library does the work (`LATAG_Corners`,
`LATAG_Shadow`, `LATAG_Opacity`, `LATAG_Ghost`, `SetLayerAttrsTagList`),
motion.library times the fades, and where windows are not composed - the
ESP32s - nothing of it is done.

The depth gadget brings a window that another one overlaps from in front
to the front, and sends a window nothing covers to the back, so that
pressing it again and again goes through every window piled on one spot.
With Shift held it sends the window to the back whatever covers it.

A window is kept wholly on its screen as it is moved and sized, by the
calls and by its title bar and sizing gadget alike; `SizeWindow` grows it
no further than the screen's edges and never moves it. With
`IPREFS_OffScreen` set - `OFFSCREEN=YES` in `intuition.prefs`, "Windows
past edges" in `SYS:Programs/Prefs` - a window may hang past the left,
right and bottom edges, as long as enough of it stays to take hold of
again: its top edge never above the screen's, 64 pixels of its width
across, and its title bar above the bottom. A window always opens wholly
on its screen, and `WA_Left` reads back signed, negative past the left
edge.

### Drawing in a window

The RastPort's (0, 0) is the window's top-left corner, border included,
so the part to draw in starts at the border's left and top widths; with
`WA_GimmeZeroZero` the inside is a layer of its own and (0, 0) is its
corner. Intuition draws the border and the gadgets from its own task,
and moves and sizes windows from it; every drawing call holds the
window's layer while it draws, so no single call is cut short by that.
**A program draws with the window's layer held** - `LockLayer` on
`WA_Layer` - around what belongs together: the window then neither
moves nor changes size between the calls, and what they draw reaches
the display at once. Text, lines and images from a description (`PrintIText`,
`DrawBorder`, `DrawImage`) are in
[Text from a description](fonts.md#text-from-a-description).

A smart-refresh window, the default, keeps what is covered and puts it
back by itself. A simple-refresh one keeps nothing and sends
`IDCMP_REFRESHWINDOW`; the program draws between `BeginRefresh` and
`EndRefresh`, which let through only the part that needs it, so it may
draw everything; when nothing is left to draw - the part was covered
again before the program got to it - nothing it draws lands. The
window's layer is held from one to the other, so
no window moves over it meanwhile: in between, only draw - no intuition
call. `IDCMP_NEWSIZE` says the size changed:

```zig
const graphics = sdk.graphics;

/// One of a window's numbers.
fn windowAttr(ib: *IntuitionBase, window: *intuition.Window, attr: sdk.utility.Tag) usize {
    var value: usize = 0;
    ib.GetWindowAttrs(window, &[_]TagItem{ .{ .tag = attr, .data = @intFromPtr(&value) }, .{} });
    return value;
}

/// Everything inside the border, with the layer held.
fn draw(window: *intuition.Window) void {
    const rp: *graphics.RastPort = @ptrFromInt(windowAttr(ib, window, wn.WA_RastPort));
    const layer: *sdk.layers.Layer = @ptrFromInt(windowAttr(ib, window, wn.WA_Layer));
    lb.LockLayer(layer);
    defer lb.UnlockLayer(layer);
    gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = ink }, .{} });
    // ... from WA_BorderLeft and WA_BorderTop to WA_Width and WA_Height
    //     less WA_BorderRight and WA_BorderBottom ...
}
```

In the loop of [Hello, world - in a window](programs.md#hello-world---in-a-window),
for a window opened with `WA_SimpleRefresh` and those two classes in
`WA_IDCMP`:

```zig
switch (class) {
    wn.IDCMP_NEWSIZE => draw(window),
    wn.IDCMP_REFRESHWINDOW => {
        ib.BeginRefresh(window);
        draw(window);
        ib.EndRefresh(window, true);
    },
    else => {},
}
```

While the user sizes a window with its size gadget, intuition takes the
next step of the sizing only when the program has replied the last
step's `IDCMP_NEWSIZE` - or has had three tenths of a second to - and at
most one step a frame. A program that draws on `IDCMP_NEWSIZE` and
replies after drawing has the window follow its drawing a step at a
time, rather than drawing a size the window no longer has. On a composed
screen the display is shown each step only then, with intuition's border
and gadgets and the program's drawing in it together - and the new size
itself, its shadow and what it uncovered: until then the display shows
the window as it was, never at a size with nothing drawn in it. What is
drawn again whole is best drawn into a bitmap of its own
(`AllocBitMapTagList`, with the window's RastPort as `BMTAG_Friend`) and
put on the window with one `BltBitMapRastPort`: drawn in place, the
window shows it cleared for as long as the drawing takes, and on a
display that is shown straight from memory that flickers.

Each step's `IDCMP_NEWSIZE` has `IEQUALIFIER_LEFTBUTTON` in its
qualifier, and the sizing ends with one that has not - also when the
pointer stood still before it was let go and the last step changed
nothing. A program whose drawing takes long draws lightly for the
steps - its last picture stretched to the new size with `BitMapScale`,
say - and in full at the end. Under windowclass, `WINDOWA_Qualifier` is
the qualifier of the message `WM_HANDLEINPUT` answered last.

A program need not draw everything again on a size. What the size added,
where the right and bottom border were, and where a gadget that moves
with an edge was are the window's ground afterwards, and its damage: the
`IDCMP_REFRESHWINDOW` that follows the size asks for exactly those, and
a window whose drawing stays where it is with the size - icons from the
top left, say - draws only them, between `BeginRefresh` and `EndRefresh`.

### Which window, and where

A program that acts on windows it did not open - one that activates the
window under the pointer, or brings a window forward - asks intuition
which window that is:

```zig
const held = ib.LockIBase(0);
defer ib.UnlockIBase(held);
if (ib.WindowUnderPointer()) |under| {
    if (under != ib.ActiveWindow()) ib.ActivateWindow(under);
}
```

- `ActiveWindow` is the window the keyboard goes to, null when none is
  active.
- `WindowUnderPointer` is the window the pointer stands over on the
  display it is on - the one a press would reach - null over a screen's
  bare ground or its bar.
- `NextWindow(after)` walks a screen's depth order, front to back: null
  gives the frontmost window of the front screen of the pointer's
  display, a window gives the one immediately behind it, and null again
  ends the walk.
- `FindWindowTitle(after, pattern)` finds a window by its title: the
  whole title, case not counted, or a pattern of utility.library's
  (`Shell#?`, `(Notepad|MultiView)#?`; `*` while `SetWildStar` makes it a
  wildcard). Null for `after` gives the frontmost match, a window the
  next one behind it; every screen is looked through, front to back, and
  a window without a title is never found. The number (`WA_Number`)
  keeps what it found past the lock.
- `FrontScreen` is the front screen of the display the pointer is on.
- `WA_Task` is the task that opened a window, read with `GetWindowAttrs`:
  which program a window belongs to. A `dos.Process` says so in its node
  (`.process`), and its CLI names the command it runs
  (`cli_CommandName`) - how the dock finds the icon to stand for a
  window in its taskbar. It is 0 for a window opened as the system's.
- `ReturnActivation(window)` is for a window that takes the keyboard
  only to hand something on - a picker of characters, a palette: it
  makes the window active again that was the active one when `window`
  last became it, and gives the gadget of that window that had the
  input - a string being typed into - its input back, the cursor where
  it was. What the program then puts into the input stream is typed
  there. False when that window has closed since, or there was none.
  `ActivateWindow` alone leaves the gadget unchosen, as a press on the
  window's bar does.
- `HideWindow` puts a window away without closing it: nothing of it is
  on the display and nothing of the input reaches it, while it stays
  open with its number, its port, its menus and its pixels, and
  `WA_Hidden` says so. What it covered is uncovered as if it had closed,
  and the activation goes where it would have gone then.
  `ShowWindow` brings it back where it was; `WindowToFront` and
  `ActivateWindow` after it, where it should come back to the front as
  well. A window nobody can bring back is a window gone, so this is for
  a program that keeps the way back - the dock's row of windows, where a
  window put away keeps its cell. On a screen whose windows are composed
  it fades out as it goes and fades in as it comes back
  (`IPREFS_WindowFade`) - or, where a window takes the hidden ones in
  (`HideControl` below), **flies** into that window's box instead, a
  picture of its pixels shrinking into the dock's row, and grows back out
  of it when it is fetched; a flight is given three times a fade's time,
  having to be followed across the screen. Either way it is away from the
  moment
  `HideWindow` is called, whatever its picture is still doing, and asked
  for the other way round while it is on its way it turns round where it
  is.
- `HideControl(window, true)` says that window takes in the hidden
  windows of its screen; the dock calls it for its own window. While a
  screen has such a window, every other window of it that can have one
  carries a **hide gadget** - the fourth gadget in the title bar, left of
  the zoom and depth gadgets - and pressing that gadget is `HideWindow`.
  Without such a window there is no gadget, since nothing would answer
  it: a program with a screen of its own gets none unless it makes one of
  its own windows the host. The host is the way back, so it is the end of
  it too: `HideControl(window, false)`, closing the window, or the task
  ending brings every hidden window of the screen back and takes the
  gadgets off. It answers false when another window of the screen already
  takes them in. A window says `WA_HideGadget` false at `OpenWindow` to
  go without the gadget; it can still put itself away with `HideWindow`.
- `HidePointer(true)` stops the pointer being drawn, wherever it is;
  `HidePointer(false)` lets it be drawn again. A window of its own that
  wants no pointer sets `WA_PointerType` instead - this is for a program
  that takes the pointer away from every screen at once, as a blanker
  does.

The windows and screens these name are their openers': they stay open,
and the depth order stays still, only while `LockIBase` is held, so the
lock goes round the asking and the acting both.

### Messages

Each thing a window was asked to tell (`WA_IDCMP`, changed later with
`ModifyIDCMP`) comes as an `IntuiMessage`: `class`, one `IDCMP_` bit;
`code` and `iaddress`, which the class gives a meaning; `qualifier`, the
keys and buttons held; `mouse_x` and `mouse_y` in the window's
coordinates; and the time, `seconds` and `micros`. `WaitIMsg` waits for
the window, and for other signals as well; `GetIMsg` takes the next
message and never waits; `ReplyIMsg` hands it back. One wake can mean
several messages, so a program takes them until `GetIMsg` answers null.

**Copy what is needed and reply at once.** The message is intuition's
again after the reply, one not replied holds back the moves and key
repeats behind it, and every one is replied before the window closes.
`IDCMP_NEWSIZE` is the one a program that draws on it replies after
drawing (above).

**One port for many windows.** A program with several windows can give
each the same port of its own (`WA_UserPort`) and wait on that one
signal: each message's `window` says whose it is. The port stays the
program's - `CloseWindow` and `ModifyIDCMP(window, 0)` take only that
window's messages off it - and is deleted after the last window on it
has closed.

| Class | When | `code`, `iaddress` |
|---|---|---|
| `IDCMP_CLOSEWINDOW` | the close gadget let go over; the window stays open until the program closes it | |
| `IDCMP_NEWSIZE`, `IDCMP_CHANGEWINDOW` | sized; moved or sized | |
| `IDCMP_REFRESHWINDOW` | a simple-refresh window has a part to draw again | |
| `IDCMP_GADGETUP` | a `GA_RelVerify` gadget finished | its termination value; the gadget |
| `IDCMP_GADGETDOWN` | a `GA_Immediate` gadget pressed | the gadget |
| `IDCMP_MENUPICK` | the menus used | the first item's menu number |
| `IDCMP_VANILLAKEY` | a key that makes one character, or a character typed by no key | the character, its code point |
| `IDCMP_RAWKEY` | a key down or up | the raw key |
| `IDCMP_ACTIVEWINDOW`, `IDCMP_INACTIVEWINDOW` | it became, or stopped being, the active window | |
| `IDCMP_IDCMPUPDATE` | a gadget told the window what changed | see [Telling the window](#telling-the-window) |
| `IDCMP_MOUSEWHEEL` | the wheel turned over the window and no gadget took it | the notches, read with `wn.wheelDown` and `wn.wheelAcross` |

`IDCMP_MOUSEBUTTONS`, `IDCMP_NEWPREFS` and `IDCMP_INTUITICKS` (ten a
second while active) are the others. A gadget in `iaddress` is the
program's and outlives the message, so its ID may be read after the
reply: `GetAttr(gc.GA_ID, gadget, &id)`.

### Dragging a picture

`BeginDrag(window, picture, hot_x, hot_y)` takes a picture along with
the pointer - an icon picked up, a few drawn together - over every
window until `EndDrag`. The display lays it over its picture on the way
to the glass, as it lays the pointer: windows go on drawing under it and
nothing waits. Its coverage shows as a pattern of dots, so a soft edge
keeps its look; a picture is at most `RTG_OVERLAY_MAX` (160) pixels each
way, and it shows on a touch panel too, where the pointer does not.

```zig
// The button went down on an icon: take hold of it where it was pressed.
const picture = rtg.Surface{ .pixels = pixels, .width = 48, .height = 48, .pitch = 48 * 4, .format = .rgba32 };
dragging = ib.BeginDrag(window, &picture, press_x, press_y);
// ... SELECTUP: let go.
const target = ib.EndDrag(window, if (taken) 0 else intuition.DRAGF_FLYBACK);
```

`EndDrag` answers the window under the pointer - the program's own,
another program's, or null over the screen's ground - and with
`DRAGF_FLYBACK` first flies the picture back to where it was taken
from. One drag at a time; a window closed while it drags ends it, and
the pointer stays on the drag's display until it ends. `C:test/Drag`
drags the five default icons.

A window that takes what is let go on it - a dock, a bin - can show
where it would land while it is still on its way: `SA_Dragging` (read
with `GetScreenAttrs`) is 1 while a picture is dragged across the
screen, by whichever program, and `SA_MouseX`/`SA_MouseY` say where.
The dock looks ten times a second and lights the entry under the
pointer.

## A window object

A window object (`classusr.WINDOWCLASS`, as in
[Buttons in a window](programs.md#buttons-in-a-window)) holds what a
window is to be - its `WA_` tags and a layout of gadgets,
`WINDOWA_Layout` - and opens it on `WM_OPEN`: as big as the layout looks
right at unless a `WA_` size says otherwise, in the middle of its screen
unless told where, and never smaller than the layout fits in. `WM_OPEN`
answers the window, or 0. `WM_CLOSE` closes it and keeps the object to
open again; `DisposeObject` closes it and disposes of the layout and
every gadget in it. The window is an ordinary one: `WM_OPEN`'s answer,
or `GetAttr(wc.WINDOWA_Window, ...)` later, is what the window calls
take - menus, titles, `ActivateGadget`, gadgets in the border. `WA_Title`
set on the object changes the title and keeps it for the next open.

The window always hears `IDCMP_CLOSEWINDOW`, `IDCMP_GADGETUP`,
`IDCMP_GADGETDOWN`, `IDCMP_MENUPICK` and `IDCMP_VANILLAKEY`; `WA_IDCMP`
adds to them. `WM_HANDLEINPUT` takes the next message, replies to it and
answers what it was as one word: the kind in the upper half
(`WMHI_CLASSMASK`), a number in the lower, or `WMHI_LASTMSG` when there
is nothing more. The message's whole `code` goes where `WmHandleInput`'s
`code` points. `IDCMP_NEWSIZE` alone is replied at the next
`WM_HANDLEINPUT`. A sizing takes its next step once the last step's
message is back, so no more than one step is ever waiting, and a program
that draws on `WMHI_NEWSIZE` - before it asks for the next message - is
never a step behind its window. On a composed screen the step is shown
only then: what intuition and the program draw for it reaches the display
together, gadgets refreshed with `QueueGadgetRefresh` before the reply
included. A program that keeps something else going from the same loop,
such as sound, gets back to it between one step and the next. One that
notes `WMHI_NEWSIZE` and draws after `WMHI_LASTMSG` has replied the step
before drawing it: the next step begins meanwhile, and the step is shown
without the program's drawing in it.

The class is in the word's high bits (`WMHI_CLASSMASK`, from bit 21
up), what goes with it in the bits below.

| Word | What | Low bits |
|---|---|---|
| `WMHI_CLOSEWINDOW` | the close gadget | |
| `WMHI_GADGETUP` | a gadget finished; `code` is what it finished with - a box's state, a choice, a level, the key that ended a line | its `GA_ID` (`WMHI_GADGETMASK`) |
| `WMHI_GADGETDOWN` | a `GA_Immediate` gadget pressed | its `GA_ID` |
| `WMHI_MENUPICK` | the menus used | the first item's menu number (`WMHI_MENUMASK`) |
| `WMHI_VANILLAKEY` | a character no gadget took | its code point (`WMHI_KEYMASK`, 21 bits) |
| `WMHI_RAWKEY` | a raw key, with `IDCMP_RAWKEY` | the key |
| `WMHI_NEWSIZE` | sized, with `IDCMP_NEWSIZE` | |
| `WMHI_ACTIVE`, `WMHI_INACTIVE` | active or not, with `IDCMP_ACTIVEWINDOW`, `IDCMP_INACTIVEWINDOW` | |
| `WMHI_IDCMPUPDATE` | a gadget told the window, with `IDCMP_IDCMPUPDATE` | its `ICSPECIAL_CODE` |
| `WMHI_MOUSEWHEEL` | the wheel, with `IDCMP_MOUSEWHEEL`, where no gadget took it | the notches down, as an `i16`'s bits; `code` has both directions |
| `WMHI_MOUSEMOVE` | the pointer moved, with `IDCMP_MOUSEMOVE` and `WA_ReportMouse` - every move while the window is active, over it or not | |

`WMHI_NEWPREFS`, `WMHI_DISKINSERTED` and `WMHI_DISKREMOVED` follow
their classes too, and `WMHI_USBCHANGE` carries `IDCMP_USBCHANGE`'s code:
a USB device attached or detached.

What the word has no room for is read from the object after it: the
keys held with the message (`WINDOWA_Qualifier`, the
`inputevent.IEQUALIFIER_*` bits) - which tells a Shift-click, or Shift
and a cursor key, from the plain one - the `GA_ID` of the gadget it
came from (`WINDOWA_GadgetID`), or `WINDOW_NOGADGET` for a message no
gadget sent, and where the pointer was (`WINDOWA_MouseX`,
`WINDOWA_MouseY`, from the window's top left corner, negative left of
or above it), which is what a `WMHI_MOUSEMOVE` is about:

```zig
const word = ib.SendMessage(object, @ptrCast(&handle));
var qualifier: usize = 0;
var gadget: usize = 0;
_ = ib.GetAttr(wc.WINDOWA_Qualifier, object, &qualifier);
_ = ib.GetAttr(wc.WINDOWA_GadgetID, object, &gadget);
const shifted = qualifier & (ie.IEQUALIFIER_LSHIFT | ie.IEQUALIFIER_RSHIFT) != 0;
```

Several windows: `WINDOWA_SigMask` is the signal a window object's
messages arrive on, 0 while it is closed. A program with several
windows, or a window and a timer, waits on all of them with `Wait` and
asks each window that woke it until it answers `WMHI_LASTMSG` - as
`SYS:Programs/Notepad` does with its find window:

```zig
var main_mask: usize = 0;
var tools_mask: usize = 0;
_ = ib.GetAttr(wc.WINDOWA_SigMask, main_object, &main_mask);
_ = ib.GetAttr(wc.WINDOWA_SigMask, tools_object, &tools_mask); // asked again after it reopens
const got = sys.Wait(@as(u32, @truncate(main_mask | tools_mask)) | exec.SIGBREAKF_CTRL_C);
if (got & main_mask != 0) mainWindow();
if (got & tools_mask != 0) toolsWindow();
```

## Objects

Gadgets, images, window objects and the connections between them are
objects of classes. A class is found by its name, or used by its pointer
when it is a private one; intuition's own are in the ROM, named in
`classusr.zig` ([intuition's classes](../README.md#intuitions-classes)),
and the gadget classes on the disk are libraries a program opens first
([Gadget classes](../README.md#gadget-classes)).

- Attributes are tags: given to `NewObjectTagList`, changed with
  `SetAttrsTagList`, read one at a time with `GetAttr`. The headers of
  the classes on the disk say of each whether it is made, set or read.
- Methods are messages: `SendMessage(object, &msg)`, a structure that
  starts with its method ID - `WM_OPEN`, `OM_ADDMEMBER`, a class's own.
  A method that has a gadget draw goes through `DoGadgetMethodA`, which
  fills in the gadget's window first (`TEM_FIND` on a textedit.gadget).
- The object is the program's until `DisposeObject`, which takes
  null as well. A layout disposes of its children, a window object of
  its layout and a model of its members: what one of those holds is not
  disposed of again.

`GetAttr` writes a `usize` and answers 0 when no class of the object
knows the attribute. A pointer comes back by `@ptrFromInt`, a signed
number by its bits: `@as(i32, @truncate(@as(isize, @bitCast(stored))))`
for a slider's `SLIDER_Level`.

**A gadget in a window is changed with `SetGadgetAttrsTagList`**, which
hands the class the window so that it can show the change;
`SetAttrsTagList` changes it without it showing. A class draws what
changed itself and answers 0; one that answers nonzero left the drawing
to the caller, who draws it with `RefreshGList`. `OffGadget` and
`OnGadget` disable a gadget and let it be pressed again.

## Connecting objects

An object can tell another what changed in it, without the program in
between. A gadget's `ICA_TARGET` is the object it tells, and `ICA_MAP`
translates the tags on the way: pairs, each turning the tag in `tag` into
the one in `data`, ending in `.{}`. The map is not copied, so it lives
as long as the connection. Every update carries the sender's `GA_ID`,
which a target that is a gadget would take as its own: the map drops it
by turning it into `TAG_IGNORE`. A slider that shows its level on a
gauge as well, while it is dragged:

```zig
const sl = sdk.gadgets.slider;
const fg = sdk.gadgets.fuelgauge;

const level_to_gauge = [_]TagItem{
    .{ .tag = sl.SLIDER_Level, .data = fg.GAUGE_Level },
    .{ .tag = gc.GA_ID, .data = sdk.utility.TAG_IGNORE },
    .{},
};

const gauge = ib.NewObjectTagList(null, fg.GAUGE_CLASS, &[_]TagItem{
    .{ .tag = fg.GAUGE_Max, .data = 64 },
    .{ .tag = fg.GAUGE_Format, .data = @intFromPtr("%ld") },
    .{},
});
const volume = ib.NewObjectTagList(null, sl.SLIDER_CLASS, &[_]TagItem{
    .{ .tag = gc.GA_ID, .data = ID_VOLUME },
    .{ .tag = sl.SLIDER_Max, .data = 64 },
    .{ .tag = icc.ICA_TARGET, .data = @intFromPtr(gauge) },
    .{ .tag = icc.ICA_MAP, .data = @intFromPtr(&level_to_gauge) },
    .{},
});
```

A connection that is already passing something on passes nothing more,
so two objects that are each other's target stop after one round.

A press beside a slider's knob takes the knob there: its middle goes
under the pointer, and the press holds it, so a drag goes on from that
place. The target hears the new level at once, as it hears a drag's
(`OPUF_INTERIM`; a window object's program sees it with
`IEQUALIFIER_REPEAT`), and letting go reports the level as a drag's end
does. A seek bar can take a picture or a sound while the press is held
and move there when it is let go.

An `icclass` object (`classusr.ICCLASS`) is a connection on its own: it
passes what it is told to its `ICA_TARGET` through its `ICA_MAP`. A
`modelclass` object is a connection with members (`OM_ADDMEMBER`, an
`OpMember` sent with `SendMessage`): what it is told goes to every member
and then to its own target, which keeps one value that several things
show in step. `SYS:Programs/MultiView` joins its scroll bars to a
picture so: each bar's target is a model, whose icclass member carries
the top of the view on to the picture.

### Telling the window

The target `ICTARGET_IDCMP` is the gadget's window: the update arrives as
`IDCMP_IDCMPUPDATE`, which the window asks for in `WA_IDCMP` like any
other class. Its `iaddress` is the changed attributes as a tag list,
mapped, which belongs to the message and goes with the reply, so it is
read before; a tag the map turns into `ICSPECIAL_CODE` has its value in
`code` as well. A window object hands it over as `WMHI_IDCMPUPDATE` with
that code, the list already gone, and the program reads what it wants
from the gadget with `GetAttr`. Which gadget told it is the `GA_ID` in
the list, which the object reads before the reply (`WINDOWA_GadgetID`);
one told while the gadget is still being worked carries
`IEQUALIFIER_REPEAT` (`WINDOWA_Qualifier`), the one told as it finishes
does not. This is how a program hears from a
gadget as it changes - a getfile gadget's chosen file
([More than buttons](programs.md#more-than-buttons)), a canvas pressed,
a textedit.gadget's view moving.

## Gadgets and layouts

intuition's own gadgets are buttons (`BUTTONGCLASS`, `FRBUTTONCLASS`), a
line of text (`STRGCLASS`), a proportional knob (`PROPGCLASS`), groups
and layouts. The rest are classes on the disk, in `SYS:classes/gadgets/`,
each a library of its own: opened before anything is made of it, and
closed after its objects are disposed of. Each has a header in
`sdk/libs/gadgets/` with its library's name, its class's name and its
tags; [More than buttons](programs.md#more-than-buttons) lists them.
`GA_ID` is the number a program tells its gadgets apart by, and
`GA_RelVerify` has a gadget report when it finishes - some classes set
it for themselves, and giving it again does no harm.

### A layout

A layout (`classusr.LAYOUTGCLASS`) sizes and places the gadgets in it,
from its own box and what each one says it needs; nothing in it is given
a place. It is a gadget itself, so layouts nest: rows in a column,
framed groups in a window. Along its row or column each child gets its
smallest size first, then grows towards the size it looks right at as
far as there is room, and what is left is shared by weight, no child past
its largest size. Across, a child with a weight fills the layout; one
with weight 0 keeps its own size. Where there is less room than the
children's smallest sizes come to, each gives up its share of what is
missing, along and across: everything stays inside the layout's box,
each child cutting its own drawing, rather than standing over its
neighbour and over the window's border.

| Tag | |
|---|---|
| `LAYOUTA_Orientation` | `LORIENT_VERT` (a column, the default), `LORIENT_HORIZ` (a row), `LORIENT_GRID` |
| `LAYOUTA_Spacing`, `LAYOUTA_Margin` | pixels between children (4) and round them (0) |
| `LAYOUTA_AddChild` | a gadget, the layout's from then on; the `CHILDA_` tags after it are about it |
| `LAYOUTA_AddSpace` | a space that shows nothing and takes the spare room by its weight: what follows goes to the far end |
| `CHILDA_Label` | text on its left; the labels of a column line up |
| `CHILDA_WeightWidth`, `CHILDA_WeightHeight` | its share of the spare room in a row, in a column (100) |
| `CHILDA_MinWidth` ... `CHILDA_MaxHeight` | its smallest and largest size - a button big enough for a finger; the largest is also the most it asks for, so an editor that wants a page can be kept to a few lines |
| `CHILDA_Align` | `CALIGN_` across and down, for a child smaller than its room |
| `CHILDA_Aspect` | its shape kept, `lg.aspect(1, 1)` for a square: in a row its width follows its height, in a column its height its width - a cover that grows with the window |
| `LAYOUTA_Frame`, `LAYOUTA_FrameTitle` | a frame round it, with a title in its top edge |
| `LAYOUTA_FrameRecessed` | the frame sunk: a groove, or with `LAYOUTA_FrameType` `FRAME_BUTTON` a hollow round a picture or a list |
| `LAYOUTA_Columns`, `CHILDA_Column`, `CHILDA_Row`, `CHILDA_ColumnSpan` | a grid's columns and cells |
| `LAYOUTA_Wrap` | a row too narrow for its children goes on in rows beneath |
| `CHILDA_Hidden` | hidden: not drawn, pressed or reached by Tab, and taking no room; shown again where it was (intuition 0.70) |
| `LAYOUTA_ModifyChild` | a child the layout has already, for the `CHILDA_` tags after it - to hide it or show it again |

What a child reports reaches the window in its own name: a button in a
layout in a layout is `WMHI_GADGETUP` with that button's `GA_ID`. A
window object sets its layout to fill the window, and the window is never
made smaller than the layout fits in; a row that wraps once the window is
narrower needs more height, and the window grows to it - a second
`IDCMP_NEWSIZE` after the first. It grows no further than the screen,
and comes back onto it where growing took it over an edge: on a screen
smaller than the layout asks for, the window is the screen's size and
what is in it is squeezed to fit. In a window from
tags, a layout fills it when it is given `GA_Left` and `GA_Top` at the
border and `GA_RelWidth` and `GA_RelHeight` less the borders.

A layout measures its children when the window opens and when it
changes size. A program that sets a child to something of another
size - a text of more lines, a longer label, a child added - sends the
window object `WM_RETHINK`: the layout is measured and placed again and
drawn at once, the window's smallest size becomes what it fits in now,
and a window too small for it grows:

```zig
_ = ib.SetGadgetAttrsTagList(info, window, &.{ .{ .tag = tx.TEXT_Runs, .data = @intFromPtr(&runs) }, .{} });
var rethink = wc.WmRethink{};
_ = ib.SendMessage(object, @ptrCast(&rethink));
```

A part of a window that comes and goes - a ribbon, a find line - is a
child hidden and shown again. It keeps its place among the others, so it
comes back where it was, and the layout disposes of it whether it is
shown or not:

```zig
_ = ib.SetGadgetAttrsTagList(layout, window, &.{
    .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(find_line) },
    .{ .tag = lg.CHILDA_Hidden, .data = 0 },
    .{},
});
_ = ib.SendMessage(object, @ptrCast(&rethink));
```

### A window of settings

The program of [Buttons in a window](programs.md#buttons-in-a-window)
with a column of settings: a string.gadget `name` with `GA_TabCycle`, a
checkbox.gadget `backups`, the slider and gauge above, and an OK button,
each added with a `CHILDA_Label` - `"_Name"`, `"_Backups"`, `"_Volume"` -
whose underlined letter works it from the keyboard. Each class is opened
first and each gadget checked before it goes into the layout: what a
layout took is the layout's to dispose of, what none took the program's
(`C:test/Gadgets` does the same). The window object has
`.{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_ACTIVEWINDOW }` among its tags,
so the field can be given the keyboard once the window is active, and
its words are read with a `code`:

```zig
var code: u32 = 0;
var handle = wc.WmHandleInput{ .code = &code };
while (true) {
    const word = ib.SendMessage(object, @ptrCast(&handle));
    if (word == wc.WMHI_LASTMSG) break;
    switch (word & wc.WMHI_CLASSMASK) {
        wc.WMHI_CLOSEWINDOW => return dos.RETURN_OK,
        // Active now: the field takes the keys.
        wc.WMHI_ACTIVE => _ = ib.ActivateGadget(name, window, null),
        wc.WMHI_GADGETUP => if (word & wc.WMHI_GADGETMASK == ID_OK) {
            var text: usize = 0;
            var ticked: usize = 0;
            _ = ib.GetAttr(gc.STRINGA_TextVal, name, &text);
            _ = ib.GetAttr(sdk.gadgets.checkbox.CHECKBOX_Checked, backups, &ticked);
            const typed: [*:0]const u8 = if (text != 0) @ptrFromInt(text) else "";
            _ = dos.stdio.Printf(dl, "%s, backups %s\n", .{ typed, @as([*:0]const u8, if (ticked != 0) "on" else "off") });
            return dos.RETURN_OK;
        },
        else => {},
    }
}
```

### The keyboard

An `_` in a gadget's `GA_Text`, or in the `CHILDA_Label` a layout gives
it, marks the next character as its key (`GA_Key`): the `_` is not drawn
and the character is underlined, where it stands in the label as its
font sets it. Any character can be a key - `_Ändern`
answers to ä and Ä alike, as a key matches whatever case it is typed
in. A window object offers every character
typed to its layout first. The gadget whose key it is is worked as a
press would work it and reports `WMHI_GADGETUP` in its own name; a line
of text is given the keyboard instead; only a character no gadget
answers to reaches the program, as `WMHI_VANILLAKEY`.

Tab and Shift-Tab move the keyboard between the fields that have
`GA_TabCycle`, in the layout's order - row by row in a grid - and a field
reports `WMHI_GADGETUP` when it is left with Return or Tab. A press
beside it or the menu button lets it go without a report, and the menu
button then opens the menus. In a field, the cursor keys, Home and End
move, and with Shift a cursor key goes to the start or the end;
Shift-Backspace takes out everything before the cursor, Shift-Delete
everything after it, and Escape puts back what was there. A field's
text is UTF-8: the cursor steps over a cluster - a letter with the
marks that follow it, a syllable whose consonants a virama joins, a
sequence a joiner holds together - Delete takes a cluster out and
Backspace one character, the one last typed and not the cluster it is
in, and `STRINGA_MaxChars` is the room in bytes, so a character goes
in only when all its bytes fit. A key that sends several characters -
a keymap's key for a whole syllable - has each of them go in as if it
were typed, the edit hooks called for each, and all of them or none:
when one is refused, the field stays as it was. `keymap.typed` tells a
key's text from an escape sequence, as `keymap.character` tells a
single character. The same holds in a textedit.gadget, which also
never breaks a wrapped row inside a cluster. The cursor stands where the letters are drawn,
and a press puts it at the letter under the pointer, in a font that
kerns its letters or sets marks on them too (`TextOffsetToX`,
`TextXToOffset`).
`ActivateGadget` gives a gadget the keyboard without a press, and only in
the active window; a window is not always active the moment it opens, so
a program waits for `WMHI_ACTIVE` as above. An `integer.gadget` given
it so hands it to its number field, ready for a number to be typed. A
gadget that hands the
program a key it does not take - a textedit.gadget passing on a menu's
shortcut or Control-C - lets the keyboard go, and the program gives it
back with `ActivateGadget` once it has done what the key asked.

A character can be typed by no key: a picker of characters, an input
method or a program writes an `IECLASS_CHARACTER` event to input.device
(`IND_WRITEEVENT`), its code the code point (U+0020 or above), an event
for each character of a text, in the text's order. The field with the
keyboard takes it as it takes a key's character. A string gadget calls
its edit hooks for it with that event, whose code is then no key's: a
hook that reads raw keys looks at the event's class first. With no
field, the active window hears `IDCMP_VANILLAKEY` (`WMHI_VANILLAKEY`)
when it listens for it; a window that listens for raw keys only is not
told. A console window's reader gets the character's UTF-8.
`cx.InvertString` makes such an event for every character the keymap
has no key for, and `C:test/Input TEXT=...` types a text this way from
a shell.

On a board with no keyboard, a field with the keyboard - a string
gadget, or one of a class that sets `GFLG_TYPING` as it makes it - brings
one up on the screen, across its bottom and at most half its height, and
takes it away when the field lets go:
[A keyboard on the screen](programs.md#a-keyboard-on-the-screen).

### Gadgets in the border

A gadget can live in a window's border: a scroll bar down the right
edge, one along the bottom. `GA_RightBorder` or `GA_BottomBorder` puts it
there, drawn with the border each time the border is; it is placed from
the edge it sits at (`GA_RelRight`, `GA_RelBottom`) and sized against
the window (`GA_RelWidth`, `GA_RelHeight`), so it stays there as the
window is sized. A border is deep enough for a bar where the sizing
gadget has its room (`WA_SizeBRight`, `WA_SizeBBottom`), and how deep it
came out is known once the window is open - which is when a window
opened without an object has its bars made, added with `AddGList` and
drawn with `RefreshWindowFrame`.

A scroll bar there is part of the frame: no channel behind the knob,
the border's colour down both sides of it, its arrows their triangles
on the border. An arrow held sinks, its whole box, as the close and
depth gadgets do when pressed, and comes up again when it is let go.

A window object makes the two scroll bars itself. `WINDOWA_VertScroller`
and `WINDOWA_HorizScroller` each take the tags of a scroller.gadget
besides its place - its `GA_ID`, `ICA_TARGET` and `ICA_MAP`, its
`SCROLLER_` numbers - and the object opens scroller.gadget, gives the
window a sizing gadget with its room in that border, places the bar
there once the window is open, keeps the window from being sized
smaller than the bar's arrows, puts it back at every open and disposes
of it with itself. The program reads the bar back to set its numbers.

A bar joined to a textedit.gadget made with `TEXTEDIT_Scrollers` false
moves the text as it is dragged. The other way round, the text tells the
window (`ICTARGET_IDCMP`) when its view moves, and on `WMHI_IDCMPUPDATE`
and `WMHI_NEWSIZE` the program sets the bar's `SCROLLER_Total`,
`SCROLLER_Visible` and `SCROLLER_Top` from `TEXTEDIT_TotalVert`,
`TEXTEDIT_VisibleVert` and `TEXTEDIT_TopVert` with
`SetGadgetAttrsTagList`:

```zig
const sr = sdk.gadgets.scroller;
const te = sdk.gadgets.textedit;

const vert_map = [_]TagItem{
    .{ .tag = sr.SCROLLER_Top, .data = te.TEXTEDIT_TopVert },
    .{ .tag = gc.GA_ID, .data = sdk.utility.TAG_IGNORE },
    .{},
};

const object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
    .{ .tag = wn.WA_Title, .data = @intFromPtr("Text") },
    .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(layout) }, // the editor in it
    .{ .tag = wc.WINDOWA_VertScroller, .data = @intFromPtr(&[_]TagItem{
        .{ .tag = gc.GA_ID, .data = 10 },
        .{ .tag = icc.ICA_TARGET, .data = @intFromPtr(editor) },
        .{ .tag = icc.ICA_MAP, .data = @intFromPtr(&vert_map) },
        .{},
    }) },
    .{},
}) orelse return dos.RETURN_FAIL;

// After WM_OPEN: the bar, to set its numbers.
var bar: usize = 0;
_ = ib.GetAttr(wc.WINDOWA_VertScroller, object, &bar);
```

`SYS:Programs/Notepad` has both bars this way, `SYS:Programs/Sheet` with
the window as their target, and `SYS:Programs/MultiView` round a picture
([Showing one](datatypes.md#showing-one)).

scrollgroup.gadget and listbrowser.gadget take bars in the border the
same way: made with `SCROLLGROUP_Scrollers` or `LISTBROWSER_Scrollers`
false, they tell where their view is - `SCROLLGROUP_Top`,
`SCROLLGROUP_TotalHeight` and `SCROLLGROUP_VisibleHeight` (and the same
across), `LISTBROWSER_Top`, `LISTBROWSER_Total` and
`LISTBROWSER_Visible` - and a bar's `ICA_MAP` turns `SCROLLER_Top` into
their top. `C:test/Scroll` and `C:test/ListBrowser` are built so.

### The wheel

A mouse's wheel goes to the window the pointer is over, active or not,
and in it to the gadget under the pointer, whether another gadget has
the keyboard or not. intuition sends that gadget `GM_WHEEL`
(`gc.GpWheel`): the notches `down` (up negative) and `across` (left
negative), with the pointer in the gadget's own coordinates. A wheel of
one direction turned with Shift held comes as `across`. A group, and so
every layout, hands it on to the member under the pointer. A gadget that
moves something answers non-zero; one that answers 0 - or a point with
no gadget under it - leaves it to the window, which tells its program
`IDCMP_MOUSEWHEEL` (a window object: `WMHI_MOUSEWHEEL`) if it asked.
A window behind a requester takes no wheel.

A notch that changes a gadget's value is reported as a press let go is:
the gadget answers `GMWR_VERIFY` with its code, and a gadget made with
`GA_RelVerify` reaches its program as `IDCMP_GADGETUP` (`WMHI_GADGETUP`)
in its own name, through any groups round it - a slider's level, an
integer field's number. A notch that only moves a view (`GMWR_TAKEN`) is
told to the target and no more.

What a notch does in the classes that take it:

| Class | A notch |
|---|---|
| `textedit.gadget` | three rows down the text, an eighth of the field across it when rows do not wrap |
| `propgclass`, `scroller.gadget` | the knob an eighth of the view along the bar, the target told as at the end of a drag - so a bar in a window's border scrolls what it is joined to |
| `scrollgroup.gadget` | three lines of its contents, where the contents under the pointer take none |
| `listbrowser.gadget` | three rows |
| `listview.gadget` | three lines |
| a data type object | an eighth of what shows, its target told the new tops - so MultiView's bars follow |
| `integer.gadget` | its `INTEGER_Step`, up for more |
| `slider.gadget`, `gradientslider.gadget` | about a thirty-second of the range (gradientslider: its skip), the knob going the way the wheel turns |
| `arc.gadget` with a knob | about a thirty-second of the range, up for more |
| `roller.gadget` | one choice, down for the next |

A class of its own takes the wheel by answering `GM_WHEEL`;
`gc.wheelNotches(msg, vertical)` gives a gadget that moves one way the
notches for that way, or the other way's when its own are 0. It moves
what it shows, draws it, and tells its target as it would after a key
or a drag; when its value changed it answers `gc.wheelVerify(msg,
code)`. It never becomes active for it.

### The pointer over a gadget

A gadget made with `GA_HoverMoves` (since 1.124) is told of the
pointer's moves over it while nothing is held - in the window under the
pointer, active or not, the innermost gadget, a member of a group
itself. intuition sends it `GM_HOVER` (`gc.GpHover`) with the pointer in
its own coordinates on each move, and once more with `gc.GMHF_LEAVE`
when the pointer goes to another gadget, off the gadgets, to another
window, or the gadget is taken out of its window. It answers the pointer
to show while the pointer is over it, a `wn.POINTERTYPE_*`, or 0 for the
window's own: a page answers the hand over a link and the I-beam over
its text. What it answers comes before the window's own pointer, by name
or a picture of its own, but not before a busy or a hidden one. A
`strgclass` gadget is made with it and answers the I-beam; made with
`GA_HoverMoves` false, it shows the window's pointer.

A gadget that only changes how it looks while the pointer is over it
needs none of this: it is drawn with `GFLG_HOVERED` set, without being
told of each move.

## How a gadget is drawn again

A program changes what a gadget shows; when the drawing happens depends
on how it asked.

- `SetGadgetAttrsTagList` hands the class the window. intuition's own
  buttons draw the change there and then. The classes on the disk ask
  intuition, which draws them soon on its own task: aside into a picture
  of the gadget's box first, however large the box, and then onto the
  window in one copy, so a gadget is never seen half drawn, and several changes that come before it gets there are
  drawn once, in the newest state. A gadget in the border is drawn over
  the border painted afresh under it, so what it no longer draws - an
  arrow let go - goes, in a window of any size. The new value is the gadget's at once -
  `GetAttr` reads it - and the display follows a moment later.
- `SetAttrsTagList` stores the value and draws nothing;
  `QueueGadgetRefresh` then has intuition draw the gadget as above.
  It never waits, so it is the call for a task that must not wait for a
  window - an animation's step ([Moving a gadget](motion.md#moving-a-gadget)),
  a worker of the program's own - and for a picture the program changed
  itself: `C:test/Widgets` draws a dot into a canvas.gadget's RastPort
  and queues the canvas.
- `RefreshGList` draws gadgets now, in place, on the caller's task:
  after `AddGList`, or for a class that left its drawing to the caller.

`SetGadgetAttrsTagList` and `RefreshGList` are not called with the
window's layer held: drawing a gadget takes it.

### Only part of it showing

A gadget may lie partly outside what shows of it: in a
`scrollgroup.gadget`, a form larger than the window is seen through a
view, and a field half past the view's edge is half drawn. That is a
gadget's clip, `GA_ClipRect`: a rectangle in the coordinates of its box,
everything until something narrows it. A group hands its clip on to its
members, intuition puts it in the GadgetInfo it makes for the gadget
(`GadgetInfo.clip`), and the RastPort `ObtainGIRPort` gives out draws
inside it and nowhere else - so a class draws as it always does, through
whichever RastPort it is handed, and a part that does not show is simply
not drawn. A class that holds gadgets of its own and shows only part of
them sets their clip, and narrows the clip in the GadgetInfo of whatever
it hands on to them while they handle it.

## Menus

A window's menus are a strip of titles in its screen's bar, each with a
panel of items, and an item with a panel of subitems. A program writes
them as a table of `NewMenu`s; `CreateMenusA` makes the strip,
`LayoutMenusA` places it for a screen and `SetMenuStrip` gives it to a
window. `ClearMenuStrip` takes it off before the strip is changed or
freed and before the window closes, and `FreeMenus` frees it.

```zig
const menu_table = [_]mn.NewMenu{
    .{ .type = mn.NM_TITLE, .label = "Project" },
    .{ .type = mn.NM_ITEM, .label = "Open...", .comm_key = "O" },
    .{ .type = mn.NM_ITEM, .label = "Export" },
    .{ .type = mn.NM_SUB, .label = "Text" },
    .{ .type = mn.NM_ITEM, .label = mn.NM_BARLABEL },
    .{ .type = mn.NM_ITEM, .label = "Quit", .comm_key = "Q" },
    .{ .type = mn.NM_TITLE, .label = "View" },
    .{ .type = mn.NM_ITEM, .label = "Grid", .flags = mn.CHECKIT | mn.MENUTOGGLE | mn.CHECKED },
    .{ .type = mn.NM_ITEM, .label = "Small", .flags = mn.CHECKIT, .mutual_exclude = 0b100 },
    .{ .type = mn.NM_ITEM, .label = "Large", .flags = mn.CHECKIT | mn.CHECKED, .mutual_exclude = 0b010 },
    .{ .type = mn.NM_END },
};

const strip = ib.CreateMenusA(&menu_table, null) orelse return dos.RETURN_FAIL;
defer ib.FreeMenus(strip);
_ = ib.LayoutMenusA(strip, screen, null);
_ = ib.SetMenuStrip(window, strip);
defer ib.ClearMenuStrip(window);
```

`comm_key` is an item's shortcut: the right command key with that
character - its first, in UTF-8, matched whatever case it is typed in -
picks it without the menus being shown, and the panel shows it
at the item's right (`NM_COMMANDSTRING` shows `comm_key` as words
there instead). `CHECKIT` makes an item that is checked or not, `CHECKED`
checks it to begin with, `MENUTOGGLE` lets a second pick uncheck it, and
`mutual_exclude` names the items of the same panel a pick unchecks, a
bit for each by its place, bit 0 the first. `NM_BARLABEL` is a
separator, which counts as an item. `NM_MENUDISABLED` and
`NM_ITEMDISABLED` disable a title or an item; `OffMenu` and `OnMenu`
change it later by menu number - `mn.FULLMENUNUM(1, mn.NOITEM, mn.NOSUB)`
is all of View. `user_data` is kept with an item
(`mn.GTMENUITEM_USERDATA`).

A pick arrives as `IDCMP_MENUPICK`, or `WMHI_MENUPICK` from a window
object, with a menu number: which menu, which item and which
subitem, taken apart with `MENUNUM`, `ITEMNUM` and `SUBNUM` and put
together with `FULLMENUNUM`; `MENUNULL` is no pick at all. The select
button pressed while the menu button is held picks several items in one
go, so each item picked names the next in its `next_select`.
`ItemAddress` finds an item from its number, and a checked item's
`CHECKED` says how it stands now:

```zig
wc.WMHI_MENUPICK => {
    var number: u32 = @truncate(word & wc.WMHI_MENUMASK);
    while (number != mn.MENUNULL) {
        const item = ib.ItemAddress(strip, number) orelse break;
        switch (mn.MENUNUM(number)) {
            0 => switch (mn.ITEMNUM(number)) {
                0 => openFile(),
                1 => exportText(), // Export's subitem 0
                3 => return dos.RETURN_OK, // Quit: the bar is item 2
                else => {},
            },
            1 => if (mn.ITEMNUM(number) == 0) showGrid(item.flags & mn.CHECKED != 0),
            else => {},
        }
        number = item.next_select;
    }
},
```

### A gadget that takes the menu button

A gadget made with `GA_MenuButton` takes the menu button pressed over
it (intuition 0.104). Intuition presses it as the select button does -
`IDCMP_GADGETDOWN` with `IEQUALIFIER_RBUTTON` in its qualifier
(`WINDOWA_Qualifier` from a window object), then `GM_GOACTIVE` with the
press as its event - and the menus stay shut. Anywhere else in the
window the menu button opens them as before, so a picture painted in
two colours keeps its menus. The class ends the press on that button's
release, so the tag is for a class that tells the two apart:
canvas.gadget (2.3) says which button holds it in `CANVAS_Button`, told
with every place and read with `GetAttr`, and palette.gadget (1.1) which
button picked a colour in `PALETTE_Button`, read after the
`IDCMP_GADGETUP` - a paint program's second colour; there the other
button puts the old pick back. `C:test/Widgets` puts white dots on its
canvas with the select button and black ones with the menu button.

```zig
const canvas = ib.NewObjectTagList(null, cv.CANVAS_CLASS, &.{
    .{ .tag = gc.GA_MenuButton, .data = 1 },
    .{ .tag = icc.ICA_TARGET, .data = icc.ICTARGET_IDCMP },
    .{},
});
// ...
wc.WMHI_IDCMPUPDATE => {
    var button: usize = cv.CANVAS_SELECT;
    _ = ib.GetAttr(cv.CANVAS_Button, canvas, &button);
    const pen = if (button == cv.CANVAS_MENU) background else foreground;
},
```

A canvas told `CANVAS_Ticks` (2.4) tells the place again at each of
intuition's ticks, ten a second, while it is pressed, so a tool that
keeps working where the pointer is held - an airbrush - hears of it
without the pointer moving. `SYS:Programs/Paint` sets it while its
airbrush is the tool.

### Titles always in the bar

A window opened with `WA_MenuBar` (intuition 0.106) keeps its menu
titles in its screen's bar while it is the active window, where the bar
otherwise says the screen's title. A click on a title opens its panel and
the menus stay up: the pointer moved along the bar opens the others, a
click on an item picks it, and a click anywhere else closes them with
`MENUNULL`. The menu button opens them as before, and the rest of the bar
still drags the screen. A window that traps the menu button
(`WA_RMBTrap`) - one that paints with it - gets its menus from the bar
all the same.

A program changes its items between `ClearMenuStrip` and
`ResetMenuStrip`, and the bar does not follow that: it is drawn again
only when the titles themselves change, a title is enabled or disabled,
or the strip stays away for two ticks. `SYS:Programs/Paint` opens its
window with it.

### By a finger

On a touch panel there is no menu button. A tap on the screen's bar - a
finger down and lifted where it came down - opens the active window's
menus, and they stay: a tap on a title opens its panel, a finger lifted
over an item picks it and closes the menus, and a tap anywhere else
closes them with `MENUNULL`. The program hears nothing it would not hear
from the button. A window with `WA_RMBTrap` gets no menus by a tap
either, and a finger dragged along the bar past its wobble pulls the
screen down as before.

A tablet - a USB one, QEMU's `usb-tablet` - says where it is across a
surface of its own: its raw mouse events and the `IECLASS_NEWPOINTERPOS`
after each carry `IESUBCLASS_TABLET`, `x` and `y` from 0 to
`IETABLET_MAX`. intuition puts the pointer as far across the display
it is on, and what it passes on - to windows, to gadgets, to the input
handlers behind it - is in that display's pixels like any other pointer
event.

A mouse that says only how far it went - every USB mouse - sends raw
mouse events marked `IEQUALIFIER_RELATIVEMOUSE` and no pointer event.
intuition adds the distance to where the pointer was, and the event goes
on down the chain as the `IECLASS_NEWPOINTERPOS` that made, button and
qualifiers kept, its `address` the board of the display it is on - as
every pointer position intuition passes on has. So an input handler behind intuition - console.device's,
which selects text with the pointer - reads one kind of event for every
pointer there is, and a handler that wants the distance itself stands
before intuition (a priority above 50).

A finger's pointer events say they are one: input.device marks the
`IECLASS_NEWPOINTERPOS` it makes for the pointer finger with
`IESUBCLASS_FINGER`. intuition lets a finger's press on a drag bar or a
size gadget wobble `TOUCH_SLOP` (8) pixels before it moves anything. A
program that wants a double click by place as well as by time - the same
word of a line of text, where a finger's second tap lands a character
off - asks `DoubleTap` with both presses as `Tap`s; one that compares what
was pressed (a row, an icon) needs only `DoubleClick`.
`C:test/Tap X Y` taps at a place, `TOX TOY` drags there, for a display
with no touch panel; `C:test/Tap DEMO` opens a screen with menus to tap.

## A ribbon

A ribbon (ribbon.gadget) is a program's commands across the top of its
window, as an office program has them: a row of tabs, and under it the
page of the tab in front, its commands in named groups of tool buttons
(toolbutton.gadget) with command.image's pictures. It goes in the
window's layout like any gadget, beside the menus or instead of them.

`sdk.gadgets.ribbon.build` makes one from a table, as `CreateMenusA`
makes menus: a line for each tab, each group after its tab, and each
entry after its group. It makes the buttons, their pictures and the
ribbon showing them, and keeps the tabs and groups the ribbon reads in
one block of memory, which `free` gives back with the pictures after the
window object has disposed of the ribbon. toolbutton.gadget,
command.image and ribbon.gadget are opened first.

```zig
const rb = sdk.gadgets.ribbon;
const tb = sdk.gadgets.toolbutton;
const command = sdk.images.command;

const table = [_]rb.NewRibbon{
    .{ .type = rb.RB_TAB, .label = "_Home" },
    .{ .type = rb.RB_GROUP, .label = "Clipboard", .glyph = command.CMD_PASTE },
    .{ .type = rb.RB_LARGE, .id = ID_PASTE, .label = "_Paste", .glyph = command.CMD_PASTE, .flags = rb.RBF_DISABLED },
    .{ .type = rb.RB_MEDIUM, .id = ID_CUT, .label = "Cu_t", .glyph = command.CMD_CUT },
    .{ .type = rb.RB_MEDIUM, .id = ID_COPY, .label = "_Copy", .glyph = command.CMD_COPY },
    .{ .type = rb.RB_GROUP, .label = "Font", .glyph = command.CMD_BOLD, .id = ID_FONT },
    .{ .type = rb.RB_SMALL, .id = ID_BOLD, .label = "_Bold", .glyph = command.CMD_BOLD, .kind = tb.TBKIND_TOGGLE },
    .{ .type = rb.RB_SMALL, .id = ID_ITALIC, .label = "_Italic", .glyph = command.CMD_ITALIC, .kind = tb.TBKIND_TOGGLE },
    .{ .type = rb.RB_TAB, .label = "T_able", .id = TAB_TABLE, .flags = rb.RBF_CONTEXTUAL },
    .{ .type = rb.RB_GROUP, .label = "Rows", .glyph = command.CMD_INSERT_ROW },
    .{ .type = rb.RB_MEDIUM, .id = ID_INSERT_ROW, .label = "Insert _row", .glyph = command.CMD_INSERT_ROW },
    .{ .type = rb.RB_END },
};
const built = rb.build(sys, ib, &table, &.{ .{ .tag = gc.GA_ID, .data = ID_RIBBON }, .{} }) orelse return dos.RETURN_FAIL;
defer built.free(sys, ib); // after the window object, which disposes of the ribbon
// built.ribbon goes into the window's layout with CHILDA_WeightHeight 0.
```

| Line | What it reads |
|---|---|
| `RB_TAB` | `label`; for a tab out of the row until the program shows it, `RBF_CONTEXTUAL`, the `id` it is shown by and the `colour` of its strip |
| `RB_GROUP` | `label`; `glyph`, the picture of the button it is folded into; `id`, its launcher's - the small button at the right of its name for the dialog with more of the same - and `reduce` |
| `RB_LARGE`, `RB_MEDIUM`, `RB_SMALL` | a tool button of that size: `id`, `label`, `glyph`, `kind` (`TBKIND_`), `labels` for a drop-down or a split button, `hint`, and `RBF_CHECKED` and `RBF_DISABLED` to begin with |
| `RB_GADGET` | `gadget`, one the program made - a chooser, a number, a check box in a layout with its label - and the `id` to find it by; it is the ribbon's from the call on, made or not |
| `RB_END` | the end |

A button reports as it would in any layout: `WMHI_GADGETUP` with its
`id`, which is the command - the IDs may be the `user_data` of the menu
items for the same commands, so one switch serves both. A toggle's code
is its new state, a drop-down's the label taken, a split button's
`TBCODE_MAIN` for its own command. A tab turned reports with the
ribbon's `GA_ID` and the tab's number; `RBCODE_MINIMIZED` means the
ribbon was minimized to its row, or brought back, and the window object
is sent `WM_RETHINK` for its new height.

`built.entry(id)` finds a button again, to show what the program knows
of: Bold checked while the text under the cursor is bold, Paste disabled
while there is nothing to paste. A button the ribbon does not show at
the moment - on another tab, or in a group folded up - is changed all
the same, and shows it once it is shown.

```zig
_ = ib.SetGadgetAttrsTagList(built.entry(ID_BOLD).?, window, &.{ .{ .tag = tb.TOOLBUTTON_Checked, .data = @intFromBool(bold) }, .{} });
_ = ib.SetGadgetAttrsTagList(built.entry(ID_PASTE).?, window, &.{ .{ .tag = gc.GA_Disabled, .data = 0 }, .{} });
// A table picked: its tab comes, and goes again with RIBBON_HideTab.
_ = ib.SetGadgetAttrsTagList(built.ribbon, window, &.{ .{ .tag = rb.RIBBON_ShowTab, .data = TAB_TABLE }, .{} });
```

Made narrower, a ribbon makes its groups smaller rather than cutting
them off: large buttons become medium, then every button small, and last
a group folds into one button with its picture, which drops the group
down. Tabs the row has no room for stand behind a », which drops their
names down. On a small screen `RIBBON_MinimizeBelow` keeps it minimized,
a tab then dropping its page down over the window. `C:test/Ribbon` shows
all of it; `SYS:Programs/Sheet` and `SYS:Programs/Notepad` have a ribbon
whose commands are their menus', and View → Ribbon hides it as a hidden
layout child. Notepad's toggles and the View menu's check marks say the
same, whichever was used.

## Requesters

`EasyRequestArgs` puts up a window with a message and a row of buttons
and waits for one to be pressed; `sdk.intuition.requesters.EasyRequest`
takes the values as a tuple and checks them against the formats when the
program is built. The message's lines are separated by `\n` and the
buttons by `|`, both RawDoFmt formats taking their values from one
stream, the message's first. The answer is 1, 2, ... for the buttons
from the left and **0 for the rightmost**, where a cancel goes:

```zig
switch (intuition.requesters.EasyRequest(ib, window, .{
    .title = "Notes",
    .text_format = "%s has changed.\nSave it first?",
    .gadget_format = "Save|Don't save|Cancel",
}, null, .{name})) {
    1 => save(),
    2 => {}, // Don't save
    else => return, // Cancel
}
```

It opens on the window's screen, or on the default public screen for a
null window. A program that goes on while the question is up opens it
with `BuildEasyRequestArgs`, asks `SysReqHandler` for the answer as the
requester's messages come (`SYSREQ_PENDING` until one counts) and closes
it with `FreeSysRequest`. A requester can also be put up inside a
window - a `Requester` with gadgets of its own, put up with `Request` and
taken down by `EndRequest` or a gadget made with `GA_EndGadget`, the
window's own gadgets not pressed while it is up (`C:test/Intuition
REQUESTER`). `DisplayBeep(screen)` is for what needs noticing and no
answer: it plays the system's beep sound through audio.device and
flashes the screen - each as `IPREFS_BeepSound` and `IPREFS_BeepFlash`
say, from `sound.prefs` - and flashes anyway when it has a sound that
cannot be heard.

### Files, fonts and screen modes

asl.library asks for a file, a font, a screen mode or a device. A requester is
made once with `AllocAslRequest`, put up as often as wanted with
`AslRequest` and freed with `FreeAslRequest`; the answer is in the
request structure, which holds until the next `AslRequest` or until it
is freed:

```zig
const asl = sdk.asl;

// ab: asl.library's base (sdk.interface.asl.AslBase), opened by asl.ASLNAME.
const request = ab.AllocAslRequest(asl.ASL_FileRequest, &[_]TagItem{
    .{ .tag = asl.ASLFR_TitleText, .data = @intFromPtr("Open a text") },
    .{ .tag = asl.ASLFR_Window, .data = @intFromPtr(window) },
    .{ .tag = asl.ASLFR_SleepWindow, .data = 1 },
    .{},
}) orelse return dos.RETURN_FAIL;
defer ab.FreeAslRequest(request);
if (ab.AslRequest(request, null)) {
    const answer: *asl.FileRequester = @ptrCast(@alignCast(request));
    // answer.drawer and answer.file, joined with dos's AddPart
}
```

`ASLFR_Window` opens it on the window's screen, `ASLFR_SleepWindow`
keeps the window from taking input while it is up, and
`ASLFR_DoSaveMode` makes it ask for a name to save under.
`ASLFR_DrawersOnly` asks for a drawer: it shows no files and has no File
field, so the answer's `file` is empty, and its New Drawer makes the
drawer typed in the Drawer field.
`ASL_FontRequest` asks for a font, and its `FontRequester`'s `attr` is
ready for `OpenDiskFont` ([Choosing and opening a font](fonts.md#choosing-and-opening-a-font)).
In a window of gadgets, getfile.gadget and getfont.gadget are a field
with a button beside it that opens these requesters
([More than buttons](programs.md#more-than-buttons)).

`ASL_ScreenModeRequest` asks for a display and a mode for a screen of
the program's own. It lists the modes of every board with a monitor on
it - a line each, the board's name and the mode's, such as
`amd.1  2560x1440@60` - and under the list says what the picked one is:
the monitor and its connector, the refresh, the colours, and whether
the board is in that mode now. Its `ScreenModeRequester` is what
`OpenScreen` takes:

```zig
const mode = ab.AllocAslRequest(asl.ASL_ScreenModeRequest, &[_]TagItem{
    .{ .tag = asl.ASLSM_MinWidth, .data = 640 },
    .{},
}) orelse return dos.RETURN_FAIL;
defer ab.FreeAslRequest(mode);
if (ab.AslRequest(mode, null)) {
    const answer: *asl.ScreenModeRequester = @ptrCast(@alignCast(mode));
    const screen = ib.OpenScreenTagList(&[_]TagItem{
        .{ .tag = sc.SA_Board, .data = @intFromPtr(answer.board) },
        .{ .tag = sc.SA_BoardMode, .data = answer.mode_id },
        .{},
    });
    // ...
}
```

It starts on the mode the board of its own screen is in, or on the one
`ASLSM_InitialBoard` and `ASLSM_InitialDisplayID` name, and next time on
the one it was answered with. `ASLSM_MinWidth` to `ASLSM_MaxHeight`
bound the sizes listed, `ASLSM_MinDepth` and `ASLSM_MaxDepth` the bits
a pixel, `ASLSM_PropertyFlags` and `ASLSM_PropertyMask` the modes'
`RTGMF_` flags (flags 0 and mask `RTGMF_INTERLACED`: no interlaced
mode), and `ASLSM_FilterFunc`'s hook is asked about the rest, an
`asl.DisplayMode` - the board and the mode - its message. A screen asks
for the mode where it is the first on its board; a board with a screen
on it stays in its mode ([Screens](#screens)).

`AslRequest` holds its caller until the requester is answered. A
program that must go on meanwhile - drawing, playing a sound - gives it
a port (`ASLFR_ReplyPort`): the requester runs on a process of its own,
the call returns at once, and an `asl.AslMessage` arrives on the port
when it is answered or given up, its `answered` saying which. Until
then the requester is the library's. `AbortAslRequest` takes it down
early - a program ending with one up calls it and waits for the message
before `FreeAslRequest`:

```zig
_ = ab.AslRequest(request, &[_]TagItem{
    .{ .tag = asl.ASLFR_Window, .data = @intFromPtr(window) },
    .{ .tag = asl.ASLFR_ReplyPort, .data = @intFromPtr(port) },
    .{},
});
// The port's signal among what the program waits for:
while (sys.GetMsg(port)) |message| {
    const reply: *asl.AslMessage = @ptrCast(@alignCast(message));
    if (reply.answered != 0) {
        // the answer is in the request structure, as after a waiting call
    }
}
```

While the desktop runs, a file dragged from it and let go on the file
requester goes to its drawer with its name in the File field
([Programs on the desktop](anvil.md#programs-on-the-desktop)).

## Trying it

| Command | Shows |
|---|---|
| `C:test/Intuition` | the default screen's size and pens; `WINDOWS` refresh, `GADGETS`, `SLIDERS`, `TEXT`, `MENUS`, `REQUEST`, `REQUESTER` |
| `C:test/Screens SWITCH` | two screens, a window on each, switched with buttons |
| `C:test/Screens MOVE BOARD=fw.0` | a screen opened on the board named, pulled down there, beside the desktop's display |
| `C:test/Input BEHIND` | the pointer as intuition passes it on, each position with the board of the display it is on |
| `C:test/Layout` | weights, alignment, labels, wrapping, shapes kept in a sunk frame, and `GRID` |
| `C:test/Gadgets` | the gadget classes in one layout, each worked by its key |
| `C:test/Settings` | tabs along a page gadget's top, its pages framed below them (`PAGE_Tabs`), framed groups |
| `C:test/Widgets` | meters, a canvas drawn into and queued and pressed with either button, codes, a chart |
| `C:test/Asl` | the file and font requesters; `DRAWERS` a drawer, `ASYNC` asked without waiting, `ABORT` taken down; `MODE` the screen mode requester, `OPEN` a screen opened in the mode answered |
| `SYS:Programs/Notepad` | a window object with menus, border scroll bars, a second window, requesters, a ribbon whose toggles follow the menu's check marks |
| `SYS:Programs/Sheet` | a canvas drawn into and pressed on, a line of text with an edit hook of its own, border scroll bars telling the window |
| `SYS:Programs/MultiView` | border scroll bars joined to a picture through a model |
