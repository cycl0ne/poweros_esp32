# Writing programs

The SDK (`sdk/`) is a Zig package of its own. A program depends on it and
builds with `addProgram`, which knows the chip, the linker script and how
to make the load file. Every library, device and resource call is
described in the [autodocs](../README.md), and the other guides say how
they work together.

```zig
// build.zig
const std = @import("std");
const poweros_sdk = @import("poweros_sdk");

pub fn build(b: *std.Build) void {
    const sdk = b.dependency("poweros_sdk", .{});
    const seg = poweros_sdk.addProgram(b, sdk, .{ .name = "hello", .root = b.path("hello.zig") });
    b.getInstallStep().dependOn(&b.addInstallBinFile(seg, "hello.seg").step);
}
```

A program for the ESP32-P4 says so with `.chip = .esp32p4`, and one for
a RISC-V 64 machine - QEMU's virt, the VisionFive 2 - with
`.chip = .rv64sbi` (the ESP32-S3 is the default). On both the code is
RISC-V and PC-relative, linked without the linker's relaxation, and the
load file holds it with its data in one segment; it reaches the ROM only
through a pointer, never by a direct call, which `addProgram` refuses. On
RISC-V 64 a pointer and a `usize` are 8 bytes, and so are the load file's
address words; a format takes a `usize` as `%zd`, `%zu` or `%zx`. A load
file names the CPU it was built for, and `LoadSeg` refuses one built for
another. A program gets its `memcpy`, `memmove` and `memset` from exec,
through the jump table: the loops the kernel has for the board's CPU
([Memory](exec.md#memory)). One whose root declares `own_memory_calls`
keeps its own.

The time comes from exec: `sys.UptimeUs()` is microseconds since the
machine came up, the clock a driver times a wait by, and
`sys.SpinUs(us)` waits that long without giving the CPU away - with a
spinlock held, in an interrupt, for a part's few microseconds between
two writes. A module that reads the machine's counter itself
(`sdk.hardware.systimer.read()`) asks `sys.GetTimeBase()` how fast it
counts. The kernel knows the rate - on a PC it measures it as it starts -
and a module is built on its own, whether it is in the ROM or loaded
from the disk: nothing under `sdk.hardware` holds it.

## Hello, world - in the shell

A command is a function `_program_entry` that gets exec's base. It opens
the libraries it needs by name and closes them again:

```zig
// hello.zig
const sdk = @import("sdk");
const dos = sdk.dos;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;

export fn _program_entry(sys: *ExecBase, _: [*]const u8, _: usize) callconv(.c) i32 {
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);

    _ = dos.stdio.Printf(dl, "Hello, world!\n", .{});
    return dos.RETURN_OK;
}
```

`zig build` makes `zig-out/bin/hello.seg`; put it on the disk with
`-Dextra=c/hello=path/to/hello.seg` and run `hello` from the shell.

## Hello, world - in a window

The shell's hello-world, with intuition.library and graphics.library instead
of dos.library, and layers.library for the window's lock: a window on the
default screen, the words drawn into its RastPort, and its messages waited
for until the close gadget is used or Ctrl-C comes:

```zig
// window.zig
const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const wn = intuition.windows;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const LayersBase = sdk.interface.layers.LayersBase;

export fn _program_entry(sys: *ExecBase, _: [*]const u8, _: usize) callconv(.c) i32 {
    const int_lib = sys.OpenLibrary(intuition.INTUITIONNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(int_lib);
    const ib: *IntuitionBase = @ptrCast(int_lib);
    const gfx_lib = sys.OpenLibrary(graphics.GRAPHICSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(gfx_lib);
    const gb: *GraphicsBase = @ptrCast(gfx_lib);
    const layers_lib = sys.OpenLibrary(sdk.layers.LAYERSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(layers_lib);
    const lb: *LayersBase = @ptrCast(layers_lib);

    // A window on the default screen, with a close gadget that tells us so,
    // and the program's name and version in the screen's title while it is
    // the active window.
    const w = ib.OpenWindowTagList(&[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr("Hello") },
        .{ .tag = wn.WA_ScreenTitle, .data = @intFromPtr("Hello 1.0") },
        .{ .tag = wn.WA_InnerWidth, .data = 240 },
        .{ .tag = wn.WA_InnerHeight, .data = 60 },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_CLOSEWINDOW },
        .{},
    }) orelse return dos.RETURN_FAIL;
    defer ib.CloseWindow(w);

    // The window's RastPort and layer, and where the inside starts.
    var rp_addr: usize = 0;
    var layer_addr: usize = 0;
    var left: usize = 0;
    var top: usize = 0;
    ib.GetWindowAttrs(w, &[_]TagItem{
        .{ .tag = wn.WA_RastPort, .data = @intFromPtr(&rp_addr) },
        .{ .tag = wn.WA_Layer, .data = @intFromPtr(&layer_addr) },
        .{ .tag = wn.WA_BorderLeft, .data = @intFromPtr(&left) },
        .{ .tag = wn.WA_BorderTop, .data = @intFromPtr(&top) },
        .{},
    });
    const rp: *graphics.RastPort = @ptrFromInt(rp_addr);
    const layer: *sdk.layers.Layer = @ptrFromInt(layer_addr);

    // The words, in the screen's text pen, with the window's layer held:
    // intuition draws the border and the gadgets from its own task.
    const text = "Hello, world!";
    lb.LockLayer(layer);
    gb.Move(rp, @intCast(left + 20), @intCast(top + 35));
    gb.Text(rp, text, text.len);
    lb.UnlockLayer(layer);

    // Wait until the close gadget is used, or Ctrl-C comes.
    while (true) {
        const got = ib.WaitIMsg(w, exec.SIGBREAKF_CTRL_C);
        if (got & exec.SIGBREAKF_CTRL_C != 0) return dos.RETURN_WARN;
        while (ib.GetIMsg(w)) |im| {
            const class = im.class;
            ib.ReplyIMsg(im);
            if (class == wn.IDCMP_CLOSEWINDOW) return dos.RETURN_OK;
        }
    }
}
```

## Buttons in a window

A window of gadgets is described rather than built: a layout
(`layoutgclass`) sizes and places the buttons, and a window object
(`windowclass`) opens a window around it - as big as the layout looks
right at, in the middle of the screen, no smaller than the layout fits
in - and hands over each message as one word, already replied:

```zig
// buttons.zig
const sdk = @import("sdk");
const dos = sdk.dos;
const intuition = sdk.intuition;
const wn = intuition.windows;
const gc = intuition.gadgetclass;
const lg = intuition.layoutgclass;
const wc = intuition.windowclass;
const classusr = intuition.classusr;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;

fn button(ib: *IntuitionBase, text: [*:0]const u8, id: usize) ?*intuition.Object {
    return ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Text, .data = @intFromPtr(text) },
        .{ .tag = gc.GA_ID, .data = id },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{},
    });
}

export fn _program_entry(sys: *ExecBase, _: [*]const u8, _: usize) callconv(.c) i32 {
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);
    const int_lib = sys.OpenLibrary(intuition.INTUITIONNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(int_lib);
    const ib: *IntuitionBase = @ptrCast(int_lib);

    // Two buttons in a row, sized and placed by the layout; the window
    // around them sized, placed and taken down by the window object.
    const row = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_HORIZ },
        .{ .tag = lg.LAYOUTA_Margin, .data = 8 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(button(ib, "Hello", 1)) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(button(ib, "Goodbye", 2)) },
        .{},
    }) orelse return dos.RETURN_FAIL;
    const object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr("Buttons") },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(row) },
        .{},
    }) orelse return dos.RETURN_FAIL;
    defer ib.DisposeObject(object); // the window, the layout, the buttons

    var open = wc.WmOpen{};
    const opened = ib.SendMessage(object, @ptrCast(&open));
    if (opened == 0) return dos.RETURN_FAIL;
    const window: *intuition.Window = @ptrFromInt(opened);

    // Each message as one word: what happened, and which gadget.
    var handle = wc.WmHandleInput{};
    while (true) {
        _ = ib.WaitIMsg(window, 0);
        while (true) {
            const word = ib.SendMessage(object, @ptrCast(&handle));
            if (word == wc.WMHI_LASTMSG) break;
            switch (word & wc.WMHI_CLASSMASK) {
                wc.WMHI_CLOSEWINDOW => return dos.RETURN_OK,
                wc.WMHI_GADGETUP => switch (word & wc.WMHI_GADGETMASK) {
                    1 => _ = dos.stdio.Printf(dl, "Hello!\n", .{}),
                    else => return dos.RETURN_OK,
                },
                else => {},
            }
        }
    }
}
```

Each gets its own `addProgram` in `build.zig`, as `hello` above, and
`zig build` makes `zig-out/bin/window.seg` and `buttons.seg`. Put them on
the disk with `-Dextra=c/window=path/to/window.seg` and
`-Dextra=c/buttons=path/to/buttons.seg` (or drop them into the tree's
`disk/c/`), and run them from the shell: `run window` keeps the shell free
while the window is open.

A program with more than the flash disks hold - a game and its data -
goes in a drawer of `games/` in the tree's root instead. Built with
`-Dgames`, the 64-bit machines' release packages and system disks
have that drawer in `SYS:Games/`: `games/Maze/Maze.rv64sbi.seg` is `SYS:Games/Maze/Maze` on
the RISC-V 64 one's (`.a64psci.seg` on the AArch64 one's,
`.x64uefi.seg` on the x86-64 one's), and any other file is on all of
them, beside the program, where `PROGDIR:` finds it.

A program can keep libraries only it uses in its own drawer instead of
`LIBS:`, and load them only when they are wanted: it opens one by its
path, `sys.OpenLibrary("PROGDIR:Libs/paintfx.library", 1)`, and the
library is loaded in the program's own process, where `PROGDIR:` is
that drawer. The program stays small, and what it seldom needs costs
memory only once it is used. Paint is built this way:
`SYS:Programs/Paint/` holds Paint, and its `Libs/` paintio.library (the
files it reads and writes) and paintfx.library (its effects, scaling
and transforms), each opened the first time one of its calls is.

The programs in `src/disk/c/` are all built this way and are the best
examples: each opens its libraries, reads its arguments with a `ReadArgs`
template and carries a `$VER:` string.

### When it stops

`s3>` is a task: it needs the scheduler, a console device and memory, so
it is gone exactly when it is wanted most. The ROM debugger is the other
half - it runs with interrupts masked, on no task, through no device and
on a stack of its own, and allocates nothing:

```
dbg> bt
   0  0x428DF23C (the ROM)
   1  0x428DCCF1 (the ROM)
   2  0x428DBDD3 (the ROM)
   3  0x40378844 (the ROM)
dbg> r                       the registers and the trap frame
dbg> d 3fc89a00 64           memory, in words
dbg> m 3fc89a00 0            one word written
dbg> b 428e5de4              a breakpoint; b off [n] takes one away
dbg> w 3fc9bbf8 8 w          a watchpoint: 8 bytes, on writing
dbg> s                       one instruction
dbg> g                       go on (q as well)
dbg> reset                   the machine started again
dbg> tasks                   what each core runs, the ready and the waiting
dbg> locks                   which task holds which semaphore
```

`tasks`, `libs`, `devs`, `resources`, `ports`, `sems` and `locks` show
exec's lists as `s3>` does, without taking their locks - the stopped code
may hold one - and with every node checked before it is followed.

The breakpoints and watchpoints are the core's own - two of each on the
ESP32-S3, two breakpoints and one watchpoint from the ESP32-P4's three
triggers - so nothing is written into the code, which could not be done
anyway: it is in flash, mapped for reading. Both cores are given the
same ones, so code stops at them on either core, and the debugger says
which core it stopped on. On the ESP32-P4 `bt` follows
the frame pointers the kernel is built with. `s` steps one instruction with every
interrupt held off, so what is stepped is the code that was stopped and
not whichever interrupt happened to be next; the stopped code's own
interrupt level is left alone, because it may be inside a `Disable`.

Going on from a breakpoint is not just returning - the address is still
the one the core stops at - so the breakpoint is held off, the one
instruction stepped, and it is put back. That step is the one visit to
the debugger that says nothing.

There are three ways in: a dead end the machine cannot run on from offers it
for a few seconds and restarts the machine if nobody answers; `debug` at the
`s3>` prompt stops a working machine and `g` sets it going again; and
`Debug(0)` from code. It talks on **both** raw ports at once - UART0 and the
chip's own USB port - and takes a character from whichever has one, because
which cable is plugged in is not something a stopped machine can ask. A Guru
is copied to both for the same reason. The ROM debugger is the ESP32s': on a
RISC-V 64 machine `debug` and `Debug(0)` say there is none, and a dead end
stops the machine with its Guru on the console.

An address is named with the code it is in, which for a program loaded
from disk is its file and the offset into it - the same offset its ELF
has, so `llvm-addr2line` turns it into a line. The
[debugging guide](debugging.md) has every command, and what to reach for
by symptom.

### More than buttons

Beyond the classes the ROM holds, `SYS:classes/gadgets/` has one library
per gadget kind, and a program opens the ones it uses before it makes
them: `checkbox`, `cycle`, `radiobutton`, `string`, `text`, `slider`,
`scroller`, `listview`, `palette`, `colorwheel`, `gradientslider`,
`tapedeck`, `fuelgauge` (a bar showing how far along something is),
`spinner` (a ring of dots going round while something goes on),
`meter` (a dial with a scale and a needle), `arc` (a ring filled to a
level, or turned by its knob), `roller` (a wheel of choices turned by
dragging), `calendar` (a month to pick a day from), `canvas` (a picture
the program draws into and the gadget shows, pressed with either button -
`SYS:Programs/Sheet`'s cells), `qrcode` and `barcode` (a text as a QR code, a Code 128 or an
EAN-13), `chart` (values over time
as lines or bars, kept by the gadget), `keyboard` (keys on the screen,
written to input.device as a keyboard's are),
`integer` (a number field with a range and stepping arrows), `chooser` (a
button that pops a list up to pick from), `clicktab` with `page` (a
row of tabs along the top of pages of gadgets, framed together),
`getfile`, `getfont` and
`getdevice` (a field with a button beside it that opens asl.library's
requester), and
`textedit` (text of many lines to edit, in UTF-8, with undo, the clipboard,
finding, line numbers and highlighting through a hook that labels each
line - what `SYS:Programs/Notepad` is made of), and
`scrollgroup` (a layout larger than the window, scrolled; `C:test/Scroll`),
`listbrowser` (a list in columns, sorted by a heading, its rows a
tree, or a list whose rows are dragged into another order, with a row
marked as the one in use and a column of pictures each row turns on and
off; `C:test/ListBrowser`), `toolbutton` (a button with a picture and a
label, as a tool bar has; `C:test/Gadgets`) and `ribbon` (a program's
commands in tabs and named groups, made from a table;
[A ribbon](intuition.md#a-ribbon), `C:test/Ribbon`). Each
has its tags in `sdk/libs/gadgets/<name>.zig`, named after the class:

```zig
const ig = sdk.gadgets.integer;

const lib = sys.OpenLibrary(ig.INTEGER_LIBRARY, 0) orelse return;
defer sys.CloseLibrary(lib); // after the gadget is disposed of
const port = ib.NewObjectTagList(null, ig.INTEGER_CLASS, &.{
    .{ .tag = gc.GA_ID, .data = 1 },
    .{ .tag = ig.INTEGER_Min, .data = 1 },
    .{ .tag = ig.INTEGER_Max, .data = 65535 },
    .{ .tag = ig.INTEGER_Number, .data = 23 },
    .{},
});
```

A `getfile`, `getfont` or `getdevice` gadget opens its requester on a process of its
own, because the press that asks for it arrives on the input handler,
which may neither draw nor wait. What was picked is written into the
field and told to the gadget's `ICA_TARGET`, so a gadget whose target is
`ICTARGET_IDCMP` tells its window and the program hears
`WMHI_IDCMPUPDATE`:

```zig
const gfi = sdk.gadgets.getfile;
const icc = sdk.intuition.icclass;

const file = ib.NewObjectTagList(null, gfi.GETFILE_CLASS, &.{
    .{ .tag = gc.GA_ID, .data = 7 },
    .{ .tag = gfi.GETFILE_TitleText, .data = @intFromPtr("Which file?") },
    .{ .tag = gfi.GETFILE_Drawer, .data = @intFromPtr("SYS:") },
    .{ .tag = icc.ICA_TARGET, .data = icc.ICTARGET_IDCMP },
    .{},
});
```

A layout groups what belongs together: `LAYOUTA_Frame` draws a frame
round it and `LAYOUTA_FrameTitle` puts a title in the frame's top edge,
both taking their room before the children are placed. `C:test/Settings`
is a window of all of this - tabs over pages, framed groups, a number
field, a chooser and a fuel gauge. `LAYOUTA_AddSpace` puts a space in a
row that takes what room is spare, so what follows it stands at the far
end; and a line whose text changes - a time, a count - keeps the room of
its widest with `TEXT_RoomFor` (or `TOOLBUTTON_RoomFor` on a button), so
the gadgets beside it never move:

```zig
const tx = sdk.gadgets.text;

const time = ib.NewObjectTagList(null, tx.TEXT_CLASS, &.{
    .{ .tag = tx.TEXT_Text, .data = @intFromPtr("0:42") },
    .{ .tag = tx.TEXT_RoomFor, .data = @intFromPtr("-00:00") },
    .{},
});
```

A line that can be longer than its room - a song's title - either ends
in three dots at the edge (`TEXT_Clipped`) or, with `TEXT_Scroll`, goes
along inside the room, there and back, so the whole of it is read; the
Player's lines do that.

A child is replaced in a window that is open: `LAYOUTA_ModifyChild`
names it and `CHILDA_Replace` gives the new one, which takes its place,
its label and its sizes; the layout disposes of the old one. Only the
child's place is drawn, the new one over what the old one left, so a
picture changes to the next with no flicker - the Player's large cover
follows the songs this way:

```zig
_ = ib.SetGadgetAttrsTagList(layout, window, &.{
    .{ .tag = lg.LAYOUTA_ModifyChild, .data = @intFromPtr(old) },
    .{ .tag = lg.CHILDA_Replace, .data = @intFromPtr(new) },
    .{},
});
```

### Text in more than one look

`text.gadget` shows runs of text each in its own font, soft style and
colour - an array of `TextRun`s (`TEXT_Runs`), or its text read as a
small markup (`TEXT_Markup`): `<b>`, `<i>`, `<u>`, `<c=#RRGGBB>`,
`<s=N>` for a size, `</>` to end the last, `<br>` for a new line and
`<<` for a `<`. With `TEXT_Wrap` it breaks the runs into lines as wide as
the gadget:

```zig
const tx = sdk.gadgets.text;

const help = ib.NewObjectTagList(null, tx.TEXT_CLASS, &.{
    .{ .tag = tx.TEXT_Markup, .data = 1 },
    .{ .tag = tx.TEXT_Wrap, .data = 1 },
    .{ .tag = gc.GA_Width, .data = 200 },
    .{ .tag = tx.TEXT_Text, .data = @intFromPtr("Press <b>OK</b> to go on.") },
    .{},
});
```

Without `TEXT_Wrap` a line ends only at a `\n`, and the lines stand as
one block in the middle of the gadget; with `TEXT_Clipped` a line too
wide for it stops at its edge in three dots. A run's colour may name one
of the screen's pens rather than a colour: `tx.screenPen(screens.DIMTEXTPEN)`
is the dim text of a line that says less, drawn as the screen's style
has that pen.

### A keyboard on the screen

On a board whose only input is a touch panel, intuition brings a
keyboard up at the bottom of the screen whenever a field gets the input,
and takes it away when the field lets go: a program does nothing for
it. A field is a string gadget, or a gadget of any class that sets
`GFLG_TYPING` in its flags as it is made - which is how a class of a
program's own that takes text, `textedit.gadget`, `string.gadget` and
`integer.gadget` among them, gets the keyboard too. `IPREFS_Keyboard` says when - `KEYBOARD_AUTO` (no keyboard on
the board, the default), `KEYBOARD_ALWAYS` or `KEYBOARD_NEVER`.
`C:test/Keyboard` turns it on and opens a field to try it with.
The setting is kept in `ENVARC:Sys/intuition.prefs` with intuition's
other seven - `DOUBLECLICK=1500 SCREENFONT=16 KEYBOARD=AUTO OFFSCREEN=NO
WIDEGADGETS=NO CORNERS=6 SHADOW=12 FADE=160` - which `C:SetPrefs` hands
to intuition at boot and `SYS:Programs/Prefs` edits. `OFFSCREEN`
(`IPREFS_OffScreen`) lets a window be moved partly past the screen's
edges, `WIDEGADGETS` (`IPREFS_WideGadgets`) makes the gadgets in the
title bars wide, and `CORNERS`, `SHADOW` and `FADE`
(`IPREFS_WindowCorners`, `IPREFS_WindowShadow`, `IPREFS_WindowFade`) are
how round a window's corners are, how far its shadow reaches and how long
it fades, where windows are composed - 0 for none; see
[A window from tags](intuition.md#a-window-from-tags).

Every setting the system keeps is a tag: `SetPrefs` changes those
given and tells every window that listens (`IDCMP_NEWPREFS`), `GetPrefs`
writes each where its tag's data points, and `GetDefPrefs` the ones the
system starts with:

```zig
var ms: u32 = 0;
_ = ib.GetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_DoubleClick, .data = @intFromPtr(&ms) }, .{} });
_ = ib.SetPrefs(&[_]TagItem{ .{ .tag = intuition.IPREFS_Keyboard, .data = intuition.KEYBOARD_NEVER }, .{} });
```

`C:SetPrefs` gives them all from `ENV:Sys` in one call: intuition.prefs,
font.prefs, palette.prefs (the [screens' pens](styles.md#the-screens-pens)),
style.prefs and sound.prefs - what a beep does: whether the display
flashes (`IPREFS_BeepFlash`), and its sound (`IPREFS_BeepSound`), none,
a tone made from the line or a sound file read whole:

```
FLASH=YES SOUND=BEEP VOLUME=80 TONE=880 DURATION=80
FLASH=NO SOUND=SAMPLE SAMPLE=SYS:Sounds/ding.wav
```

It also hands audio.prefs to audio.device, makes the locale
locale.prefs describes the system's default
([locale guide](locale.md#setting-the-default-envsyslocaleprefs)), and
hands display.prefs to rtg.library, which reads it itself: the mode
each output comes up in, its mirror, its brightness and which board is
the first ([rtg guide](rtg.md#settings-displayprefs)).

The keyboard is a window opened with `WA_NoActivate`: a press on it
reaches its gadgets and leaves the active window - and the field being
typed into - as they were. A program may open one of those too, for a
palette of tools that should not take the keys from the window being
worked in.


### Text on the clipboard

A program that copies or pastes text does it with iffparse.library, on
its own task: `iffparse.clip.writeText(ip, text)` puts a text on the
clipboard as a `FORM FTXT` - a `CSET` chunk that says UTF-8 (106), then
the text in a `CHRS` - and `iffparse.clip.readText(sys, ip)` hands back
the text there in UTF-8, in memory of the caller's to `FreeVec`. A clip
whose `CSET` names Latin-1 (4) or code page 1252 (2252) is converted,
and one without a `CSET` is taken as UTF-8 when the whole of it is and
as code page 1252 when it is not.
textedit.gadget's `copy`, `cut` and `paste`, the text datatype's
`DTM_COPY` and `SYS:Programs/Sheet` all go through them, so text copied in
one is pasted in any of the others:

```zig
const ip: *IFFParseBase = @ptrCast(sys.OpenLibrary(sdk.iffparse.IFFPARSENAME, 0) orelse return);
defer sys.CloseLibrary(@ptrCast(ip));
_ = sdk.iffparse.clip.writeText(ip, "Hello");
if (sdk.iffparse.clip.readText(sys, ip)) |text| {
    defer sys.FreeVec(text.ptr);
    use(text);
}
```

## Regular expressions

regexp.library matches text with regular expressions in ECMAScript's
syntax: alternatives, groups with names and without, lookahead and
lookbehind, back references, greedy and lazy quantifiers, the classes
`\d \s \w`, Unicode's properties with `\p{...}`, and with the `v` flag
classes of strings, nested, intersected (`&&`) and subtracted (`--`);
`(?i:...)` and its kind change the flags for part of a pattern.
`CompileRegExp` makes a pattern into a `RegExp` once, and from then on
it is only read, so any number of tasks match with it at once.
`MatchRegExp` finds the first match from a byte on, as ECMAScript finds
it, and fills a `Capture` for each group - the whole match first, then
each `(` from the left: its first byte and the byte after its last,
`REGEXP_UNSET` where the group took no part. `CountRegExpGroups` says how
many that is, the whole match counted, and `FindRegExpGroup` which one a
name is.

```zig
const regexp = sdk.regexp;
const rb: *RegExpBase = @ptrCast(sys.OpenLibrary(regexp.REGEXPNAME, 1) orelse return);
defer sys.CloseLibrary(rb.lib());

const pattern = "(?<key>\\w+)=(?<value>[^;]*)";
var report = regexp.Error{};
const re = rb.CompileRegExp(pattern, pattern.len, regexp.REGEXPF_UNICODE, &report) orelse {
    var why: [128]u8 = undefined;
    _ = rb.Fault(report.code, "Settings", &why, why.len);
    _ = Printf(dl, "%s at byte %lu\n", .{ @as([*:0]const u8, @ptrCast(&why)), @as(u64, report.offset) });
    return;
};
defer rb.FreeRegExp(re);

const text = "size=12;name=Work";
var groups: [3]regexp.Capture = undefined; // the match, key, value
var start: usize = 0;
while (rb.MatchRegExp(re, text, text.len, start, &groups, 0) == 1) {
    const value = groups[@intCast(rb.FindRegExpGroup(re, "value", &groups))];
    use(text[value.start..value.end]);
    // Past the match - a byte past one that is empty.
    start = if (groups[0].end > groups[0].start) groups[0].end else groups[0].end + 1;
}
```

The text is UTF-8 and needs no NUL at its end: a character is a whole
UTF-8 sequence, U+10000 and above too, and a byte that starts none is a
character of its own, U+DC00 plus its value, which `.` takes and
`\uDCxx` names - so a text that is not all UTF-8 still matches, byte for
byte. `REGEXPMF_LATIN1` reads every byte as the character of its value
instead. The flags are ECMAScript's: `REGEXPF_IGNORECASE` (`i`),
`REGEXPF_MULTILINE` (`m`), `REGEXPF_DOTALL` (`s`), `REGEXPF_STICKY` (`y`),
and `REGEXPF_UNICODE` (`u`) or `REGEXPF_UNICODESETS` (`v`), which choose
the strict syntax, `\u{...}` and `\p{...}`, and Unicode's simple case
folding for `i` - without them `i` compares by upper case. `\p{...}`
asks unicode.library for its sets, which only the 64-bit machines' ROMs
have; elsewhere it does not compile (`REGEXPERR_PROPERTY`).

`ReplaceRegExp` makes a new text with the first match, or every one
(`REGEXPRF_ALL`), replaced by a template - `$&` the match, `$1` to `$99`
a group, `$<name>` a named one, `` $` `` and `$'` the text before and
after it, `$$` a dollar -, given back with exec's `FreeVec`;
`SubstituteRegExp` writes one match's replacement into a buffer of the
caller's. `EscapeRegExp` makes a text into a pattern that matches just
it. `Fault` says why a pattern did not compile, in the locale's language.

A pattern is compiled down the stack a level for each group or class
inside another: `CompileRegExp` stops with `REGEXPERR_NESTING` while
4 KiB of the task's stack is left, and backtracking while matching uses
memory of its own, never the stack, ending with `-REGEXPERR_NOMEM` where
there is none and with `-REGEXPERR_BREAK` at a Ctrl-C. regexp.library is
on the disks of the 64-bit machines, in the `gui` set; `C:Search REGEXP`
([dos](dos.md#text-in-files-csearch)) and a web form's `pattern` use it,
and `C:test/RegExp` compiles and matches a pattern and prints each group
with its time.

## Numbers as text

numeral.library writes a double or a whole number as text and reads a
double from text, in any radix from 2 to 36. `FormatDouble` writes as few digits as read back as
the same double (`NUMERALF_SHORTEST`: `0.1` for 0.1,
`0.30000000000000004` for 0.1 + 0.2), a number of significant digits
(`NUMERALF_PRECISION`), or a number of digits after the point
(`NUMERALF_FRACTION`), the last two up to `NUMERAL_MAXDIGITS` (101) and
in radix 10, a tie rounded away from zero. It answers the length the
whole text takes and writes as much as fits, a NUL after it, so a call
with no room asks how much is needed:

```zig
const numeral = sdk.numeral;
const nb: *NumeralBase = @ptrCast(sys.OpenLibrary(numeral.NUMERALNAME, 1) orelse return);
defer sys.CloseLibrary(nb.lib());

var text: [32]u8 = undefined;
_ = nb.FormatDouble(1234.5678, 10, 2, numeral.NUMERALF_FRACTION, &text, text.len); // "1234.57"
_ = nb.FormatDouble(1e21, 10, 0, numeral.NUMERALF_SHORTEST, &text, text.len); // "1e+21"
const length = nb.FormatDouble(-0x1p-1074, 2, 0, numeral.NUMERALF_NOEXPONENT, null, 0); // 1077
```

An exponent is written where ECMAScript's `toString`, `toPrecision`
and `toFixed` write one; `NUMERALF_EXPONENT` always writes one and
`NUMERALF_NOEXPONENT` never. It follows `e` in radix 10, `p` in radix 2,
4, 8 and 16, where it is an exponent of 2, and `@` in the others.

`FormatInteger` writes a whole number of 64 bits as its digits in any
radix, the same way into the same kind of room: unsigned, or signed with
`NUMERALIF_SIGNED`, which reads the value's bits as an `i64` - 66 bytes
hold the longest with its NUL, 64 binary digits and a sign, and 21 every
decimal one:

```zig
_ = nb.FormatInteger(@bitCast(@as(i64, -42)), 10, numeral.NUMERALIF_SIGNED, &text, text.len); // "-42"
_ = nb.FormatInteger(0xFFFFFFFFFFFFFFFF, 36, 0, &text, text.len); // "3w5e11264sgsf"
```

`ParseDouble` reads the number a text starts with and says in `used`
how many bytes it took - `12.5px` gives 12.5 and 4 -, NaN and 0 where
the text starts with no number. With a radix of 0 it reads radix 10, or
radix 16 after `0x`; `NUMERALPF_PREFIXES` adds `0o` and `0b`,
`NUMERALPF_LEGACYOCTAL` reads `017` as octal, `NUMERALPF_UNDERSCORES`
passes over a `_` between digits, and `NUMERALPF_INTEGER` stops before a
point or an exponent. In radix 10 and the powers of two the double is
the nearest to the exact value of every digit, however many there are.

None of the calls allocates or waits, so any task, and an interrupt,
may call them; each takes up to 1 KiB of the caller's stack, and a decimal
number of more than 38 digits read takes 800 bytes more. numeral.library
is on the disks of the 64-bit machines, in the `gui` set;
`C:test/Numeral` reads a number and writes it again with the time each
took, and `C:test/Numeral CHECK` holds the calls against known answers,
writes 20000 numbers and reads them back, and writes whole numbers in
every radix.

## When a check fails

Programs are built ReleaseSafe, so an overflow, an index out of bounds or a
null unwrapped is caught where it happens. `addProgram` gives every program
the SDK's panic handler (`sdk/program.zig`, `sdk.exec.panic`), and a failed
check is a Guru on the serial console that says what failed and where:

```
*** Software Failure.
*** Guru Meditation #81000101.42071B16
*** index out of bounds: index 5, len 2
*** in EchoArgs at +0x51A
*** Task "Shell Process [2]" at 0x3C084148
*** task held, and asked about on the display
```

**The machine runs on.** The task that failed is held where it is - it
never runs another instruction - and a Software Failure requester on the
display names it, on every board with a display:

- **Suspend** leaves it held for good, with whatever it holds, while
  everything else goes on.
- **Kill** ends it. It is started again on its own stack and ends as if
  its code had returned: the semaphores it held go to whoever waits for
  them, its final code runs - a process closes its streams, so a shell's
  window goes - intuition closes the windows it left open, and its
  private memory (`MEMF_PRIVATE`) is freed, each a line on the log. Its
  shared memory, the libraries it opened and the files it had open stay,
  since something else may still use them; `C:Avail OWNERS` shows what it
  left under its number. A program run from a shell runs on the shell's
  process, so Kill ends that shell. `s3> kill <number>` does the same to
  any task, failed or not. `C:test/MemOwner CRASH` (or `ALERT`) fails on
  purpose holding a semaphore, a window and private memory, and
  `MemOwner WAIT` in another shell waits for that semaphore.
- **Reboot** starts the machine again.

That is so whenever the task can be held: not in an interrupt, nothing
masked, no spinlock held, not intuition's own input task, none of the
display's locks in its hands, and a screen open to ask on. Anything else
is a dead end the machine cannot run on from:
it keeps the end of the system log over the restart (the last words,
below), offers the ROM debugger for a few seconds, and restarts -
`*** restarting` - unless the debugger is taken, after which it stays
stopped (`*** system halted`). A RISC-V 64 machine has no ROM debugger
and keeps no last words: such a dead end prints its Guru and
`*** system halted`, and the machine stays stopped.

`81000101` is `AN_ProgramPanic`. The fourth line names the loaded file and
the offset into its code, which is the address in the program's linked ELF
(its code is linked at 0). The offset is the return address of the call
into the handler, so the call itself is just before it - 3 bytes on the
ESP32-S3, 4 on the RISC-V chips, or 2 after a call through a pointer:

```sh
llvm-symbolizer --obj=<the program's ELF> 0x517
```

The ELF is what `addProgram` links before it makes the load file: the
`compile exe <name>` step's output in Zig's cache. A failure in the ROM
says `in the ROM` instead, and its address is looked up in
`zig-out/bin/kernel`.

A panic handler is handed no base, so it finds exec through
`sdk.exec.AbsExecBase`, the one fixed address in the system, and reports
with `AlertAt`. Code that is handed SysBase keeps using what it was
handed.

### A stack that runs out

A command runs on a stack of its own, `CLI_DEFAULT_STACK` (16 KiB on the
ESP32s, 32 KiB on the 64-bit boards, whose frames are wider) unless the
shell's `Stack` command set another size. A window of gadgets uses
more of it than its size suggests: a layout in a group in a page, and
every message passing through several calls, each with a frame on a
register-window stack.

The bottom words of every stack - a task's, and the one a command runs on -
hold a guard. exec looks at it each time it switches away from the task,
and once more when the command ends; a stack that ran past its end has
written over it, and that is a Guru at that moment rather than wherever
the overflow landed. Found when the command ends, its task is held and
asked about as any failed check is; found as the task is switched away
from, nothing can be held, and the machine stops:

```
*** Software Failure.
*** Guru Meditation #8100000E.7C063C20
*** a task's stack ran past its end
*** Task "Shell Process [1]" at 0x3C06C518
```

`8100000E` is `AN_StackProbe`. A command that needs more is run after
`Stack 32000`; a task a program makes is given more with `CreateTask`'s or
`NP_StackSize`'s size. Code that needs more for a while runs on a stack of
its own: exec's `NewStackRun` makes one for the call, and `StackRun` runs
on one the caller keeps, which suits a call made often - a library whose
calls go deep has them run there, whatever stack its caller has. The
bottom 16 bytes of a stack are the guard's, not the task's. A task's own
block holds its stack below and its Task above, so a stack that runs past
its end does not take the Task with it.

An interrupt taken while a task runs is served on that task's stack: its
registers are saved right below where the task's stack pointer stands,
and the handlers run below them - up to about 1.3 KiB on the 64-bit
machines and 0.8 KiB on the ESP32-S3. A stack sized to what its task's
own code takes runs over only when an interrupt comes at the task's
deepest moment, now and then, so a task needs that much room above the
deepest its code goes.

So every task the system makes has a stack of `4096 * @sizeOf(usize)`
bytes - 16 KiB on the 32-bit chips, 32 KiB on the 64-bit ones, as
`CLI_DEFAULT_STACK` - unless its code needs more, and a program's tasks
take the same: it is what `CreateTask` gives for a size of 0, what
`CreateNewProc` gives without `NP_StackSize`, and what a handler is
started with when its mount entry names no `StackSize`. A stack that has
to be in internal memory on an ESP32 - the flash's task, the Wi-Fi's, a
core's idle task - has 8 KiB there, as internal memory is too small for
more each.

### Memory written where it should not be

`MemDebug ON` in a shell switches memory debugging on, and `MemDebug OFF`
off again; `memdebug on` and `off` at the serial console's `s3>` do the
same. A kernel built with `-Dmemdebug=true` has it on from the start, so
the blocks the system makes as it comes up are walled too: a block
allocated before the mode was on has no wall. It is meant for hunting one
bug, not for running with.

- **A wall behind every new block:** 16 bytes, holding the size asked for
  and a pattern from there. `FreeMem` checks it: a program that wrote past
  the end of its block - even one byte into the rounding - is told with a
  recoverable alert, `AN_MemWall` (`01000105`), and a line on the log
  naming the block, how far it was written and the owner's number. The
  block is freed all the same.
- **New memory holds `0xABADCAFE`** unless `MEMF_CLEAR` asked for zeros,
  and **freed memory holds `0xDEADBEEF`**: a pointer read from either is
  plainly wrong, and a write to freed memory is found when `AllocMem`
  hands that memory out again (a line on the log).
- **A wide stack guard**, 256 bytes, for a task started meanwhile with a
  stack of 4 KiB or more, and for a command's stack: a frame bigger than
  the narrow guard still lands in it.

`MemDebug CHECK` looks at every wall and all free memory at once and
names what is wrong - for a wall, the block's owner by number and, while
it runs, by name - and ends with `WARN` when it found anything;
`MemDebug` alone tells the counts (`s3> memdebug check` and `memdebug`).
A program switches and checks with exec's `MemDebug` call. With
`C:test/MemOwner OVERRUN` and `AFTERFREE` both kinds of mistake can be
watched being found. The memory each block takes grows by its wall while
the mode is on.

### A 64-bit field in a structure

A 64-bit field is `align(4)` (`size: u64 align(4)`): a call with an odd
number of stack arguments leaves the code below it 4 bytes off an 8-byte
boundary, and a structure that asked for 8 would fail ReleaseSafe's
`@alignCast` there. The SDK refuses one of its own structures that
forgets.

A default value - what `x.* = .{}` copies, or the fields a structure
starts with - is a constant the compiler builds from the fields, and it
aligns a structure whose 64-bit fields all sit on 8-byte places to 8,
whatever the fields say. Put inside another structure at an offset that
is not a multiple of 8, such a structure lands 4 bytes further on in the
default than where the code reads it, and every field after it starts
out with its neighbour's value. The build refuses that, naming the field:

```
error: libs.dos.dosasl.AChain.info is at offset 12, and
libs.dos.dos.FileInfoBlock has its 64-bit fields on 8-byte places, so a
default value puts it 4 bytes further on: give it an 8-byte place (see
sdk/sdk.zig)
```

A field moved ahead of it, or one more word before it, gives it an 8-byte
place. The SDK's structures and every program's and module's own are
checked as they are built: whatever their public declarations hold, and
the kernel's `rom_modules`.

## Finding a device

A program that needs a kind of device - a terminal a serial line, a disk
tool a block device - asks for the command set, not for a name.
expansion.library's `ObtainDeviceUnits` lists every unit of every device
whose ROM tag says it speaks that set (`DEVIF_*`,
sdk/libs/expansion/devices.zig): the ROM's devices and those in DEVS: and
its drawers, none of them opened, loaded or started to find out. A node
is a `DeviceUnit`: `node.name` what OpenDevice takes ("usb/acm.device"
for a file in DEVS:usb/), the unit, the device's version, what it speaks,
and a label - what the board calls the unit, or the device's own name for
it.

```zig
const list = eb.ObtainDeviceUnits(devices.DEVIF_SERIAL, null) orelse return;
defer eb.ReleaseDeviceUnits(list);
var it = list.iterator();
while (it.next()) |node| {
    const unit: *const devices.DeviceUnit = @ptrCast(@alignCast(node));
    // unit.node.name, unit.unit, unit.label ...
}
```

A device says what it speaks in its ROM tag: a `ResidentDevice`
(sdk/libs/exec/resident.zig, `RTF_DEVICEINFO`), with its command sets and
where its units come from - the board's parts of a kind, one unit each,
labelled by the part's `PART_Label`, or a count with labels of its own.
A device whose units come and go - telnet.device's and ssh.device's,
a connection each - counts none and is not listed; a network device's
units are the board's network parts of its chip, so openeth.device is
listed in QEMU and esp32s3wifi.device on a board with the S3's radio. The call
reads DEVS: each time, so a program asks once and keeps the answer.
`ShowConfig DEVICES [SPEAKS=serial]` prints the list:

```
1.System:> ShowConfig SPEAKS=serial
device                   unit  version  where  speaks                    unit is
serial.device               1    1.3    ROM    stream,serial             QEMU's second serial port
serial.device               2    1.3    ROM    stream,serial             QEMU's third serial port
usb/acm.device              0    1.0    DEVS:  serial,usbclass           ACM 0
usbserial.device            0    1.3    ROM    stream,serial             USB-Serial-JTAG
```

For a person to pick from, asl.library's device requester shows the
same list, a line per unit with what the board calls it
(`ASL_DeviceRequest`, `ASLDR_Speaks`; the answer is a
`DeviceRequester`: the device's name, the unit and its label), and a
`getdevice` gadget is a field that opens it - what
`SYS:Programs/Terminal`'s settings window is made of.
`C:RequestDevice serial` asks from a script and writes
`"serial.device" 1`.

```zig
const gd = sdk.gadgets.getdevice;

const line = ib.NewObjectTagList(null, gd.GETDEVICE_CLASS, &.{
    .{ .tag = gd.GETDEVICE_TitleText, .data = @intFromPtr("Which serial line?") },
    .{ .tag = gd.GETDEVICE_Speaks, .data = devices.DEVIF_SERIAL },
    .{ .tag = gd.GETDEVICE_Device, .data = @intFromPtr("serial.device") },
    .{ .tag = gd.GETDEVICE_Unit, .data = 1 },
    .{ .tag = icc.ICA_TARGET, .data = icc.ICTARGET_IDCMP },
    .{},
});
// After WMHI_IDCMPUPDATE: GETDEVICE_Device and GETDEVICE_Unit are what
// OpenDevice takes.
```

A UART's unit is open on the pads its board part names
(`PART_PinDataOut`, `PART_PinDataIn`): serial.device takes them from
gpio.resource at the unit's first open and gives them back at its last
close, so another driver may have the connector's pins while no program
has the line.

## The system log

Everything written to the serial console - `sdk.exec.kprintf`, which is
`RawPutFmt` with the values, and the kernel's own lines - is kept by exec
in a ring from the first byte of the boot: 16 KiB, unless the board says
otherwise (`SYSTAG_LogSize`). Each line gets the time since the boot and
its writer in front, the running task's name, or `int` in an interrupt,
and goes into the ring whole, so that lines written on several cores at
once never mix there; a task's lines go out on the port in turn, in the
ring's order:

```
[   1.595693 Background CLI [2]] openeth.device: the Ethernet MAC does not answer
```

**Levels.** A line is an error, a warning, information or a debugging
detail. `kprintf` writes information; `sdk.exec.klog` writes at the level
it is given, and a line that is not information has its level's letter
after the prefix:

```zig
sdk.exec.klog(sys, sdk.exec.LOG_WARNING, "sdcard.device: card %d not answering\n", .{unit});
// [  12.345678 sdcard] W: sdcard.device: card 0 not answering
```

exec keeps information and up. A line below the level kept is not
written at all - not to the port, which is polled and slow, not to the
log - so a debug line costs nothing until it is asked for. `Log LEVEL
debug` keeps everything from then on, `Log LEVEL warning` only errors and
warnings; at boot the level is `ENV:Sys/loglevel`'s when it names one. A
program changes it with `LogControl(LOGCTRL_LEVEL, level)`, which answers
the level before. An alert's lines are written whatever the level.

**Reading it.** `Log` shows it (`LINES 20` for the last twenty lines,
`FROM 12.5` from 12.5 seconds after the boot on), follows it (`FOLLOW`,
until Ctrl-C) and saves it (`SAVE` into `RAM:Log/system.log`, `TO <file>`
anywhere else). A program reads it the same way: every byte has a
running number, and `ReadLog` copies what follows a number and moves the
number on; `SetLogSignal` has a task signalled when the log grows, at
most every ten ticks.

```zig
var position: u64 = 0; // the oldest byte the ring still holds
var buffer: [512]u8 = undefined;
while (true) {
    const count = sys.ReadLog(&position, &buffer, buffer.len);
    if (count == 0) break;
    _ = dl.Write(dl.Output(), &buffer, @intCast(count));
}
```

**On the USB console.** Both boards' console is the chip's USB port,
and the raw port is UART0 - a second cable on the 7B, not wired at all on
the ES3C35P. Where the board says so (the ES3C35P) the log goes to the USB
console too, from the first line of the boot: the raw port writes it
there itself until usbserial.device starts, and from then on that
device's own task copies it between the console's writes. `Log MIRROR ON`
and `OFF` switch it on any board.

**To a syslog server.** `Run >NIL: Log SYSLOG 10.0.0.2` sends what the
log holds and then every line as it comes, a UDP datagram each, to port
514 (or `host:port`). S:Network-Startup starts it when
`ENVARC:Sys/net/syslog` names a server.

**Into a file, through a power cut.** `Run >NIL: Log FOLLOW TO
Work:system.log` writes what the log holds and then each piece as it
comes, and after each asks the file's handler to put everything written
on the medium (`ACTION_FLUSH`, sent with `DoPkt`): a file system keeps an
open file's writes until it is closed, and a cut would lose them all. So
the file holds the log up to the last piece before a power cut, or before
a machine that stopped - read it after the next start. The file is
written anew each time; on flash, each piece is a write of the medium.

**The last words.** On the ESP32s a dead end that nobody answers - no
debugger asked for within a few seconds - restarts the machine rather
than halting it, and keeps the last 4 KiB of the log in RTC memory, which
a software reset does not touch. The next boot puts them at the head of its log, between
`---- the last words of the boot before ----` and `---- the end of them
----`, and says so on its second line; `Log` shows them. Reboot in the
Software Failure requester keeps them too. The reset button clears that
memory: it powers the chip down.

## Keeping others out: semaphores, spinlocks and Disable

Three ways keep two pieces of code from changing the same thing at once,
each for its own case:

| | Holds for | The others | For |
|---|---|---|---|
| `ObtainSemaphore`/`ReleaseSemaphore` | as long as needed, waits included | a task that wants it sleeps until it is given back | a file, a screen, a device's unit: what its holder works on at length |
| `AcquireLock`/`ReleaseLock` | a few hundred cycles | one that wants it tries again until it is free | a few fields or a list changed in a few lines - and with `LOCKF_INTERRUPT`, what an interrupt touches too |
| `Disable`/`Enable` | a few lines | no interrupt runs, on any core | what exec's own interrupts touch: the vectors, the server chains, the software interrupt queues |

The task queues are **not** among them. Each core has ready and waiting
lists of its own, and those lists, the state and signals of the tasks on
them, and what that core runs are under **that core's** lock, which
`LockCoreTasks(core)` takes and `Signal`, `Wait` and the rest take for
themselves. So a signal sent waits for no interrupt handler, a core
choosing what to run next waits for no `Disable`, and two cores
signalling tasks of their own wait for nothing at all.

Which one is a question of what the holder does:

- an interrupt touches it too: a `LOCKF_INTERRUPT` spinlock;
- the holder waits, or calls what may - `DoIO`, `AllocMem`, `OpenLibrary`,
  another library's call, printing: a semaphore;
- otherwise - a few lines, a node added or taken off: a spinlock.

**No bare atomics on data that may be in PSRAM.** This chip has no atomic
instruction that works there: `@atomicRmw` on PSRAM compiles and runs, and
is not atomic between the two cores. A `Lock` works anywhere.

exec's own lists are each under a lock of their own, and a program that
walks one takes it with `LockExecList`, which hands the list back locked,
and gives it back with `UnlockExecList`. The memory, port and semaphore
lists are under spinlocks, so the walk copies what it wants and prints
after:

```zig
var names: [32][24]u8 = undefined;
var count: usize = 0;
const ports = sys.LockExecList(sdk.exec.EXECLIST_PORTS).?;
var it = ports.iterator();
while (it.next()) |node| : (count += 1) {
    if (count == names.len) break;
    copyName(&names[count], node.name);
}
sys.UnlockExecList(sdk.exec.EXECLIST_PORTS);
// ... print names[0..count] now ...
```

A **spinlock** is an `exec.Lock`, made once with `InitLock`: a name for
the alerts that mention it, its place in the lock order, and
`LOCKF_INTERRUPT` when an interrupt takes it as well.

```zig
sys.InitLock(&unit.lock, "mydev unit", sdk.exec.LOCKORDER_DRIVER, sdk.exec.LOCKF_INTERRUPT);

// In a task, and in the unit's interrupt server alike:
sys.AcquireLock(&unit.lock);
unit.pending += 1;
sys.ReleaseLock(&unit.lock);
```

While a lock is held, task switching on the core stops, and with
`LOCKF_INTERRUPT` its interrupts are masked too, so a task holding a lock
its own interrupt needs cannot be interrupted into a spin. `AttemptLock`
takes the lock only if it is free and answers at once.

**The rules**, which exec checks on every call:

- Nothing that may wait while a lock is held: no `Wait`, `DoIO`,
  `ObtainSemaphore` or file. `Wait` with a lock held is a dead end. Nor
  `AllocMem`: when memory runs short it runs the low-memory handlers,
  which expunge libraries.
- Locks in one order. Each has a number (`LOCKORDER_DRIVER` and up for a
  program's or a driver's own, `LOCKORDER_SYSTEM` and up for exec's), and
  a lock is taken only while every lock held has a smaller one. Taking
  them in different orders on two cores could leave each waiting for the
  other; taking them out of order is an alert naming both.
- A lock an interrupt takes is a `LOCKF_INTERRUPT` lock; a plain one taken
  in an interrupt is an alert.

A broken rule is a recoverable alert (`AN_LockRule`), and the call goes on -
but for `Wait`. A lock taken again on the core that holds it would spin for
good, so it is a dead end (`AN_LockDeadlock`) instead.

A lock may live anywhere. In internal memory taking it is one
compare-and-set instruction; in PSRAM, where this chip has none, exec takes
it under a guard word in internal memory, with interrupts masked for those
few instructions.

### A library's or a device's own calls

exec opens, closes and expunges a library under locks of its own, so its
vectors keep to a few rules:

- **Open and Close run inside the library's own lock** (`Library.lock`):
  two of them never run at once on one library, and the open count is a
  plain field changed there. Opens of different libraries run at once, and
  nothing of exec's is held - an Open may start a task and wait for it.
- **A Close does not expunge its library.** When the last Close leaves it
  marked to go (`LIBF_DELEXP`), exec expunges it after the Close has
  answered.
- **An Expunge that goes takes its library off the list with
  `DetachLibrary`**, then frees what it holds - closing the libraries it
  opened is allowed - and its memory, and answers the segments it was
  loaded in: the `seg_list` its init was given. exec hands them to
  ramlib.library, which unloads them once the Expunge has returned
  (exec 1.25); a module from the ROM answers null. One that stays answers
  null without detaching.
- A library that hands each opener **a base of its own** gets that base
  back in its Close with nothing of exec's held (the base is on no list),
  and changes its own open count under `Library.lock` itself. A Close
  that lets the library go answers its segments, as its Expunge would.

### When the code goes

A task that runs code someone else unloads - a server's sessions, a
device's unit task, a library's own process - must be gone before that
code goes. exec says when it is:

- `SetTaskEndMsg(task, msg)` has `msg` replied to its reply port once the
  task has ended and nothing runs on its stack any more; dos's
  `NP_EndMsg` sets it for a process. A message, not a signal, so a server
  counts every session that has gone.
- `NP_HoldLibrary` hands a process an open count of a library whose code
  it runs; dos closes it once that code has returned, so the library
  cannot be expunged under it.

## Several cores

The kernel runs on every core of the chip - the ESP32s' two, the
VisionFive 2's four U74s and QEMU virt's four harts - and `-Dcores=1`
builds one that keeps to one. Each core has a dispatcher of its own and
ready and waiting lists of its own, a core with nothing worth running
takes work from another's, and a task runs on whichever core is free - so
tasks really do run at once, and what keeps them apart has to hold on
every core:

- **Nothing stops the whole machine.** exec's lists, every library's
  vectors and every module's own data are under locks of their own, which
  hold on every core; a task made ready runs as soon as a core is free.
- **Disable** masks this core's interrupts and holds off the other cores'
  interrupts and Disables as well. The devices' interrupts are all core
  0's. It does not hold off the other cores' dispatchers: each core's
  task queues have a lock of their own, which `LockCoreTasks(core)`
  takes.
- **A spinlock** stops task switching on its own core only, which is all
  it needs: another core spins until it is free.
- **The cycle counter** (`sdk.hardware.cpu.ccount`) is each core's own,
  and the cores' do not agree. A wait of a few microseconds is
  `cpu.spinCycles`, which keeps the task on one core while it counts.
- **The chip's clock and reset registers** - the ESP32s' SYSTEM, the
  JH7110's clock and reset generators - are shared by every driver on
  every core: a driver changes them inside `Disable`.

A task that has to stay on one core - code written for one core, or one
that drives a core's own hardware - is kept there with `SetTaskAffinity`,
or from its first instruction: with that core's number in the `Task`
handed to `AddTask`, or with `NP_Affinity` when dos makes it. A task names
no core by default (`exec.ANY_CORE`) and runs wherever there is room:

```zig
radio.task = .{
    .node = .{ .name = "radio", .pri = 5 },
    .core = 0, // no core but 0 ever runs it
    .sp_lower = @intFromPtr(stack),
    .sp_upper = @intFromPtr(stack) + stack_size,
};
_ = sys.AddTask(&radio.task, &radioCode, null);
```

The idle tasks are pinned one to each core, and so is the Wi-Fi vendor
code, to core 0. A task is on the lists of the core that owns it - the
core it last ran on - and a core with nothing worth running takes the
best task it may run from another core's list, which is how the work
spreads. There is no one list of the machine's tasks, so a program that
wants them all walks the cores: `LockCoreTasks(core)` answers one core's
ready and waiting lists with that core's lock held, from core 0 up until
it answers null, and `CoreTask(core)` answers what that core runs - a
running task is on neither list. That is how `ShowInfo TASKS` lists every
task once, with the core it is on and the core it is pinned to. A task
that moves between cores while such a walk is made may be seen twice or
not at all: one core's lists are held at a time, so a listing of the
machine is a sweep and not one moment. `FindTask(name)` makes the same
walk but never misses a task that exists: a search that found nothing
while a task was moving between cores searches again. `CoreCount()`
answers how many cores the machine runs - the numbers 0 to one less than
it are the ones those calls take - so a program keeps room per core by
what the machine says rather than by a number of its own.
`ReadCoreTimes(core, &times)` answers how a core has spent its time since
it started - in tasks, idle, in interrupts, in cycles of its clock, counted
at every exception rather than sampled (the VisionFive 2's U74s stop
their cycle counters while they sleep, so there an idle core's sleep is
timed on the timebase and counted as idle as well); read it twice and
divide the differences for how busy the core was in between, which is what
`SYS:System/CPULoad` charts. Each task's own share is its `timeRun()`,
counted at the same moments - read under its core's lock, as
`ShowInfo TASKS` reads the tasks - which `C:Top` shows: the running
tasks, then the ready ones, then the waiting ones, the busiest first in
each. On the `s3>` console `cores` shows what each
core runs and what has held its interrupts off longest - the system's
interrupt lock, the cache engine, each device source and interrupt line -
which is what makes a driver's interrupt late (`cores reset` starts the
count again), and `cores share off` keeps the other cores to their own
tasks, which is how a fault is told from one that only shows with
several cores.
`C:test/Cores` sets tasks on each other through all of the above - FREE
lets them run flat out, PIN shares them out over the cores in turn - and
checks that nothing overlapped and nothing was lost, and on a machine of
more than one core looks the tasks up by name the whole time, each of
which `FindTask` has to find.

A program with more to do than one core gets through hands some of it to
the others - a task of its own, a job in parts, a job beside it: [Work on
more cores](cores.md).

## A kernel on an AMD graphics device

On a machine with an AMD graphics device - the x86-64 NucBox - a program
can run code of its own on the device's graphics block: a kernel, run by
the block's compute engine on many threads at once. `amdgpu.resource`
runs one queue of jobs on that engine for every program, mapped by the
block's own scheduler: `StartGPUCompute` starts it once the block runs
(`StartGPUGraphics`, which the `amd` board does as the machine comes
up), and answers at once where it already runs.

A kernel is written in Zig, as an exported function of the kernel
calling convention, and built by the build's own compiler for the
block's processor (gfx1103) with `addGPUCode`, which links it into a code
object the program embeds:

```zig
// kernels/fill.zig: word i of `out` set to `value + i`, a thread a word,
// in groups of 64 threads.
export fn fill(out: [*]addrspace(.global) u32, value: u32, count: u32) callconv(.kernel) void {
    const index = @workGroupId(0) *% 64 +% @workItemId(0);
    if (index < count) out[index] = value +% index;
}
```

```zig
// build.zig
const code = poweros_sdk.addGPUCode(b, b.path("kernels/fill.zig"), "fill");
const seg = poweros_sdk.addProgram(b, sdk, .{
    .name = "fill",
    .root = b.path("fill.zig"),
    .chip = .x64uefi,
    .imports = &.{.{ .name = "gpu_code", .module = b.createModule(.{ .root_source_file = code }) }},
});
```

The program loads the code object into the device's memory
(`LoadGPUCode`), finds the kernel by its name (`FindGPUKernel`) and runs
it (`SendGPUKernel`): how many groups in each of three dimensions, how
many threads in each group, and its arguments, which are copied, so they
need not stay. Each run is a job on the queue, whose number
`WaitGPUCompute` waits for; what the kernel wrote is in the memory once
the job is done. Its addresses are the device's: a piece of the device's
own memory by its `device` address (`AllocGPUMemory`), a buffer of the
machine's by where it is mapped for the engines (`MapGPUMemory`), whose
writes the CPU reads at once, without a cache written back or dropped.
Mapped that way a buffer is uncached in the graphics block, so that
each read and each write of a kernel's is one of the memory's; with
`GPUMAP_CACHED` it goes through the block's second-level cache, which a
compute job's end writes back and the next one's start drops - for what
a kernel reads and writes in small pieces, many to a line. What the
kernel wrote is the CPU's once its job is done, and what the CPU wrote
the kernels' from the next job on; the DMA engine's reads may be
answered from the cache, so a buffer it reads is mapped without the
flag. A buffer of that kind a job given up by a reset wrote to is
neither written by the CPU nor freed until a job sent after the reset
is done, as the cache may still write it back.
`MapGPUMemory` answers a buffer of the device's own memory as well -
where the machine has it, as `AllocGPUMemory` gives it, or in the
device's memory window - with its `device` address, mapping nothing;
in the window it first flushes the device's host data path, which the
CPU's writes there pass, so what the CPU wrote is the kernel's.
`AvailGPUMemory` says how much of the device's own memory
`AllocGPUMemory` has free - in all, or the largest piece
(`GPUAVAIL_LARGEST`), which holds any pieces whose pages add up to it,
one after the other - and how much it hands out of, free or not
(`GPUAVAIL_TOTAL`): what lies between the bottom and the top 64 MiB,
which are the firmware's, 384 MiB of a Radeon 780M's 512.

```zig
const ab: *AMDGPUBase = @ptrCast(sys.OpenResource(amdgpu.AMDGPUNAME) orelse return error.NoDevice);
const image = @embedFile("gpu_code");
var code: amdgpu.GPUCode = .{};
if (!ab.StartGPUCompute() or !ab.LoadGPUCode(image.ptr, image.len, &code)) return error.NoCompute;
defer ab.FreeGPUCode(&code);
var kernel: amdgpu.GPUKernel = .{};
if (!ab.FindGPUKernel(&code, "fill", &kernel)) return error.NoKernel;

const count = 4096;
const buffer = sys.AllocVec(count * 4, exec.MEMF_ANY) orelse return error.NoMemory;
defer sys.FreeVec(buffer);
var mapped: amdgpu.GPUMemory = .{};
if (!ab.MapGPUMemory(buffer, count * 4, 0, &mapped)) return error.NotMapped;
defer ab.UnmapGPUMemory(&mapped);

const Arguments = extern struct { out: u64, value: u32, count: u32 };
const arguments: Arguments = .{ .out = mapped.device, .value = 7, .count = count };
const dispatch: amdgpu.GPUDispatch = .{
    .groups = .{ count / 64, 1, 1 },
    .threads = .{ 64, 1, 1 },
    .arguments = &arguments,
    .argument_bytes = @sizeOf(Arguments),
};
const job = ab.SendGPUKernel(&kernel, &dispatch);
if (job == 0 or !ab.WaitGPUCompute(job, 1000)) return error.NotDone;
```

A kernel gets the address of its arguments and its group's number, and
private memory for what it keeps in arrays it indexes as it runs: the
queue's scratch, a piece of the device's memory made the first time a
kernel needs it - 32 waves for each of the graphics block's compute
units, each with the private bytes the kernel's descriptor gives its
lanes - and made again larger, once every job sent before is done, for
a kernel that needs more; it is kept from then on, up to a 32nd of the
device's memory. A kernel that needs more than that is given a scratch
of its own instead, for the waves of its dispatch that can run at once,
made once every job before it is done and given back once its own is:
it runs alone, and the next kernel with private memory waits for it. A
kernel whose stack grows as it runs - recursion, a call it cannot see
the end of, an array of a size it works out, which its properties say
(`GPUKERNEL_DYNAMIC_STACK`) - is given the dispatch's `stack_bytes` a
lane for it, 1 KiB (`GPUDISPATCH_STACK_BYTES`) where it names none, or
its own private bytes where those are more; a stack that grows past
that is not stopped. A kernel that needs a trap handler, its dispatch's
packet or its arguments in its registers is refused, as are more than
256 bytes of arguments, more than 64 KiB of group memory and more than
1024 threads in a group - the system's log says why. `SendGPUCompute`
puts the engine's own packets on the queue instead,
`GetGPUComputeState` says how far it is and where its scratch is, and a
scratch made for one job while it is in use. `C:test/Gpu COMPUTE`
starts the queue and tries it with the kernel above, with one that
keeps a table of 128 words a thread in private memory and with one that
recurses, a frame of 32 bytes a call; on the NucBox a job is 12 us from
sent to done, the kernel fills 16 MiB of the device's memory in 1 to
1.2 ms and of the machine's, mapped, in 1 to 2 ms, the one with the
table runs over 64 KiB in 1812 us, the scratch it is given 6389760
bytes - 384 waves of 16640 - and the one that recurses 24 calls deep
with 1 KiB of stack a lane in 2.4 ms, the queue's scratch made 384 waves
of 33024 bytes for it. 48 calls deep with 2 KiB, which would need 25
MiB, past the 16 MiB the queue keeps at most, it runs over 64 KiB in
2.7 ms with a scratch of its own of 384 waves of 65792 bytes, and over 8
KiB in 2.0 ms with one of 64 waves; each is given back once its job is
done, the queue's own kept as it was.

A job that is not done in time - a kernel that runs on, a wait on memory
nothing writes - holds every job after it until the program resets the
queue (`ResetGPUCompute`), which answers the last job it gave up. The
reset first lets the waves on the engine finish, starting no group
more, so that each group of the job it gives up ran whole or not at
all, and resets the waves only where they do not finish within 100 ms.
The engine goes on to the next jobs while a job's kernels run, and a
job's end waits for the kernels of every job before it: so where the
reset ends waves still running, the end of every job the engine had
got to comes as the queue stops, and all of those are given up, done
or not; the jobs after them are written to the queue again and run.
Where the waves finish, or the engine itself is held in a job's
packets, by a wait (`GPUPACKET_WAIT_REG_MEM`), that job alone is given
up. `WaitGPUCompute`
answers false at once for a job given up; what its kernels wrote stays
written, and a job written again runs from its start. `GPURESET_PIPE`
resets the engine's pipe as well, which the reset also does by itself
where the queue does not stop. `C:test/Gpu COMPUTE RESET` holds the
engine twice by a wait, resetting the queue alone and then with its
pipe, and spins a kernel's waves on a word: on the NucBox the resets
take 3.3, 5.1 and 103 ms, the spin's waves given 100 ms to finish
first; the held job is given up alone, the fill and
the empty jobs after it are done right; the spin gives up all five jobs
the engine had got to - the fill after it, which had run, with them -
and the kernels after the resets are right.

Where the queue cannot be reset - the scheduler does not take it off
or map it again, or it does not answer once mapped - or where the
program asks for it (`GPURESET_BLOCK`), the whole graphics block is
reset. Every job not done on the compute engine is given up; the DMA
engine is given 100 ms to finish its jobs and then rinses the block's
caches, so that what the kernels wrote is in memory, and where it does
not finish its jobs not done are given up too; the power manager
resets the block alone, and the block and both queues start again
where they were, their jobs' numbers going on. `WaitGPUCompute` and
`WaitGPUDMA` answer false for a job given up, and `GetGPUComputeState`
and `GetGPUDMAState` count the block's resets. The reset shuts the
memory window, which is let through again once the power manager
answers. `C:test/Gpu COMPUTE RESET WHOLE` holds the DMA engine on the
same word as the spinning waves and resets the block: on the NucBox it
runs again 174 ms on - 110 of them the DMA engine's time to finish, 40
the power manager's reset and 24 the start - the three compute jobs and
both DMA jobs are given up, the display counts its frames through it,
the DMA engine's fill after it is right and the window holds; with the
DMA engine idle the block runs again 65 to 74 ms on.

```zig
const job = ab.SendGPUKernel(&kernel, &dispatch);
if (job == 0) return error.NoCompute;
while (!ab.WaitGPUCompute(job, 1000)) {
    if (ab.ResetGPUCompute(job, 0) == 0) break;
}
if (!ab.WaitGPUCompute(job, 0)) return error.NotDone;
```

A kernel may take its arguments as one `extern struct` by value, which
the program fills in as the same type, so that the two cannot disagree
on where each lies; every function a kernel calls is `inline`, as a
call would want a stack. The `amd` board's own kernels are written that
way (`src/rom/libs/rtg_driver/amdboard/kernels/`): what each thread does
to its pixel is a function over an address space, which the kernel runs
over the device's memory and a host test runs over the host's, held
there to graphics.library's own result for the same pixels.
