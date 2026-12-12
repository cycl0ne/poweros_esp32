# Files and processes: dos.library

dos.library gives a program files, directories and the names they are
found by, reads a command's arguments, and starts processes and shells.
It stores nothing itself: every name leads to a handler, a process that
serves one device - a file system, a console, a pipe - and dos turns
each call into a packet for it. The guide goes from what a command uses
most (files, names, locks, patterns, arguments, errors) to processes,
variables, the device list and the handlers underneath. Every call is in
the [reference](../autodocs/dos.md), the structures and constants are in
`sdk/libs/dos/`, and [Writing programs](programs.md) builds a whole
command, from `build.zig` to the shell.

- [The layers](#the-layers)
- [Files](#files)
- [Buffered reading and writing](#buffered-reading-and-writing)
- [Names and paths](#names-and-paths)
- [Locks and directories](#locks-and-directories)
- [Patterns](#patterns)
- [Command arguments](#command-arguments)
- [Errors, return codes and Ctrl-C](#errors-return-codes-and-ctrl-c)
- [Processes](#processes)
- [Running commands and shells](#running-commands-and-shells)
- [Variables](#variables)
- [Being told of a change](#being-told-of-a-change)
- [Record locks](#record-locks)
- [The device list and assigns](#the-device-list-and-assigns)
- [Handlers and packets](#handlers-and-packets)
- [Disks at boot](#disks-at-boot)
- [Consoles](#consoles)

The examples are pieces of a command whose `_program_entry` has opened
the library as `dl`, as in
[Hello, world - in the shell](programs.md#hello-world---in-the-shell),
with `dos`, `exec`, `rdargs`, `Printf` and `TagItem` standing for
`sdk.dos`, `sdk.exec`, `sdk.dos.rdargs`, `sdk.dos.stdio.Printf` and
`sdk.utility.TagItem`, and `ExecBase` and `DosBase` for
`sdk.interface.exec.ExecBase` and `sdk.interface.dos.DosBase`.

## The layers

```
 program        Open, Read, Lock, MatchFirst, ReadArgs, CreateNewProc ...
    |
 dos.library    names to handlers, buffers, processes, the device list
    |  DosPacket (ACTION_FINDINPUT, ACTION_READ, ACTION_LOCATE_OBJECT ...)
 handler        flashfs-handler (DH0:), posfs-handler and fat-handler (DH1:,
    |           SD0:, DU0: ...), ram-handler, con-handler (CON:, RAW:, AUX:),
    |           pipe-handler, nil-handler
 exec device    flash.device, sdcard.device, usb/disk.device, console.device,
                serial.device
```

Names are C strings, locks and file handles are pointers, and the sizes
in a `FileInfoBlock`, an `ExAllData` record and an `InfoData` are 64-bit.

A process is a task that dos knows: it has a port for packets, a current
directory, an input and an output, local variables, and the error code
`IoErr()` reads. A command runs on its shell's process. Many calls work
from a plain task too, which has none of those; each call's CONTEXT in
the reference says which.

## Files

`Open(name, mode)` answers a `FileHandle`, or null with the reason in
`IoErr()`. `MODE_OLDFILE` opens an existing file, `MODE_NEWFILE` a new
one or an existing one emptied, `MODE_READWRITE` an existing one or a new
one, shared with others. `Read` and `Write` move bytes, one packet each:
`Read` answers how many it read, 0 at the end and -1 on an error; `Write`
how many were written, or -1. `Seek(fh, position, mode)` counts from
`OFFSET_BEGINNING`, `OFFSET_CURRENT` or `OFFSET_END` and answers the
position before the move, so `Seek(fh, 0, OFFSET_CURRENT)` reads where
the file is. `Close` gives the handle back, once, even when it answers
false. A position is an `i64` on every machine - `Seek`'s and
`SetFileSize`'s arguments and answers - so a file past 2 GiB is reached
on a 32-bit one too; a count that `Read` and `Write` move is a machine
word, `isize`.

```zig
/// One file into another, a kilobyte at a time.
fn copyFile(dl: *DosBase, from_name: [*:0]const u8, to_name: [*:0]const u8) bool {
    const from = dl.Open(from_name, dos.MODE_OLDFILE) orelse return false;
    defer _ = dl.Close(from);
    const to = dl.Open(to_name, dos.MODE_NEWFILE) orelse return false;
    var buffer: [1024]u8 = undefined;
    while (true) {
        const got = dl.Read(from, &buffer, buffer.len);
        if (got == 0) return dl.Close(to);
        if (got < 0 or dl.Write(to, &buffer, got) != got) {
            _ = dl.Close(to); // IoErr keeps the Read's or Write's reason
            return false;
        }
    }
}
```

A console answers a `Read` with what has been typed, which can be fewer
bytes than asked without being the end. `OpenFromLock`, `DupLockFromFH`,
`ParentOfFH`, `ExamineFH` and `NameFromFH` lead from a lock to an open
file and back; `SetFileSize` cuts or grows a file.

`CopyFH(to, from, length)` asks the handler both files are on to copy
the bytes itself: on a network share (smb-handler) the server copies
them, and they never cross the network. It answers the bytes copied, 0
at `from`'s end, or -1; `ERROR_ACTION_NOT_KNOWN` means it cannot - the
files are on two handlers, or theirs does not copy - and the caller
copies them with `Read` and `Write`, from the positions it stopped at.
C:Copy and the desktop ask in pieces of 16 MiB, so Ctrl-C and Stop are
seen between them.

```zig
const copied = dl.CopyFH(to, from, 16 << 20);
if (copied < 0 and dl.IoErr() == dos.ERROR_ACTION_NOT_KNOWN) {
    // Read and Write, as above
}
```

**A file whole**: `ReadFile(name, most, requirements, &length)` reads
it into memory of its own - `AllocVec` with `requirements`, given back
with `FreeVec` - with a NUL after its bytes, so a text comes as a C
string, and their number in `length`. A file of more than `most` bytes
is refused (`ERROR_OBJECT_TOO_LARGE`), so a settings file that has grown
wild cannot take all the memory there is. An empty file is the NUL
alone, `length` 0.

```zig
var length: usize = 0;
const bytes = dl.ReadFile("ENV:Sys/locale.prefs", 64 * 1024, exec.MEMF_ANY, &length) orelse
    return dl.IoErr();
defer sys.FreeVec(bytes);
const text = bytes[0..length];
```

### Reading and writing without waiting

`Read` and `Write` wait for the handler's answer. `StartRead(fh, buffer,
length, request)` and `StartWrite` send the same packet and return at once;
`WaitRequest(request)` waits for it and gives what Read or Write would
have - the count, 0 at a read's end, or -1 with IoErr - and
`CheckRequest(request)` says whether it is back without waiting. A program
that reads one file and writes another lets both handlers work at once
this way: the next piece is read while this one is written.

A request comes from `AllocDosObject(DOS_REQUEST, tags)` and goes back
with `FreeDosObject`, which waits for one still out. It answers at a port
of its own - a signal of the task that allocated it - unless the tag
`ADO_ReplyPort` names one, which several requests and the program's own
messages may share; WaitRequest takes only its own message off it and
leaves the rest as they were. The buffer is the caller's again once the
request is back.

The requests on one handle run in the order they were started, each from
where the one before ended. Starting one gives up the handle's buffer as
Seek does, so it reads or writes from the caller's position; on a console
a read takes what was typed ahead and is back at once. Every other call
on the handle - Read, Write, the buffered calls, Seek, SetFileSize,
CopyFH, ExamineFH, Flush, Close - waits for its requests first, and their
answers stay in them for WaitRequest. A handler cannot give a packet
back, so a program that stops waits for what is out.

```zig
const next: *dos.DosRequest = @ptrCast(@alignCast(dl.AllocDosObject(dos.DOS_REQUEST, null) orelse return error.NoMemory));
defer dl.FreeDosObject(dos.DOS_REQUEST, next);
var got = dl.Read(from, &piece[0], piece_len);
var at: usize = 0;
while (got > 0) : (at ^= 1) {
    if (!dl.StartRead(from, &piece[at ^ 1], piece_len, next)) return dl.IoErr();
    const written = dl.Write(to, &piece[at], got); // while the next is read
    got = dl.WaitRequest(next);
    if (written < 0) return dl.IoErr();
}
```

### A file's digest: C:Hash

`C:Hash FILE/M,ALGO/K,CHECK/S,TO/K,ALL/S,QUIET/S` writes a line for each
file its patterns reach, in sha256sum's form - the digest in lower-case
hex, two spaces, the name - so a list made here checks on another system
and one made there checks here. `ALGO` is `CRC32`, `MD5`, `SHA1`,
`SHA224`, `SHA256` (without `ALGO`), `SHA384` or `SHA512`; all but
CRC-32 come from crypto.library. `ALL` steps into directories, `TO`
writes the list to a file and leaves that file out of it, and with no
`FILE` Hash reads its input and names it `-`.

`CHECK` takes the files as lists: each line's file is opened by its name
from the current directory and called `OK` or `FAILED`, or named with the
reason it could not be read; `QUIET` leaves the OKs out. BSD's tagged
lines (`SHA256 (name) = digest`) and SFV files (`name CRC32`) are read
too. A line's algorithm is `ALGO`'s, else its tag's, else the one its
digest's length belongs to. Names are UTF-8 in a list, as other systems
write them, and Latin-1 on the disk. Hash ends with 5 when a file did not
match or could not be read, and with 10 when a list had no line it
understood.

```
Hash Work:Downloads ALL TO=RAM:sums
Hash CHECK RAM:sums QUIET
Hash archive.lha ALGO=CRC32
```

## Buffered reading and writing

Each handle has a buffer, allocated on its first buffered call
(`dos.stdio.BUFFER_SIZE`, 1024 bytes), and the buffered calls send a
packet only when it is empty or full. They read with `FGetC`, `UnGetC`
(up to four characters pushed back), `FGets` (a line, its newline kept)
and `FRead`, and write with `FPutC`, `FPuts`, `FWrite` and `VFPrintf`;
`PutStr`, `WriteChars` and `VPrintf` write to `Output()`.

`dos.stdio` packs a format's values: `Printf(dl, format, .{...})` writes
to `Output()`, `FPrintf(dl, fh, format, .{...})` to a file. The format is
RawDoFmt's, checked when the program is compiled: `%d %u %x %c` take
values of up to 32 bits - `%c` a code point, written in UTF-8 - `%ld %lu %lx` 64-bit ones, `%zd %zu %zx` one
as wide as a `usize` - 32 bits on the ESP32s, 64 on RISC-V 64 - and
`%s` a NUL-terminated string.

```zig
// Every line of a file, numbered.
const fh = dl.Open(name, dos.MODE_OLDFILE) orelse return dos.RETURN_ERROR;
defer _ = dl.Close(fh);
var line: [256]u8 = undefined;
var count: u32 = 0;
while (dl.FGets(fh, &line, line.len)) |text| {
    count += 1;
    _ = Printf(dl, "%4u %s", .{ count, @as([*:0]const u8, @ptrCast(text)) });
}
```

Every handle starts in `BUF_LINE`: written out at each newline on a console,
when the buffer is full on anything else. `SetVBuf` picks `BUF_FULL`,
`BUF_NONE` or `BUF_ASYNC` instead, and can give the handle a buffer of the
caller's.
`Flush` writes out what waits and gives back what was read ahead. `Close`,
`Seek`, `Read` and `Write` take what the buffer holds into account
themselves, so buffered and unbuffered calls mix on one handle. A prompt
without a newline needs `Flush(Output())` to be seen.

`BUF_ASYNC` (dos.library 1.15) splits the buffer in two halves and gives
the handle a request of its own, one signal of the task that set it.
Reading, the next half is read ahead while the program takes from this
one; writing, a full half is written behind while the program fills the
other. `Read` and `Write` go through the halves too, so a program that
reads or writes a file in a loop has the handler working beside it with
one `SetVBuf`, at the cost of the copy every buffered call has - a
program that keeps its own buffers uses requests instead. A write behind
that failed is told by the call that next needs its half - a write,
`Flush` or `Close` - and its bytes are lost. `Seek`, a turn from reading
to writing and `Flush` wait for what is out and give back what both
halves read ahead. On a console `BUF_ASYNC` is `BUF_LINE`.

```zig
// Hash a file with the next 128 KiB read while this one is hashed.
const in = dl.Open(name, dos.MODE_OLDFILE) orelse return dos.RETURN_ERROR;
defer _ = dl.Close(in);
if (dl.SetVBuf(in, null, dos.BUF_ASYNC, 256 << 10) < 0) return dos.RETURN_ERROR;
var piece: [128 << 10]u8 = undefined;
while (true) {
    const got = dl.FRead(in, &piece, piece.len);
    if (got <= 0) break;
    hash.update(piece[0..@intCast(got)]);
}
```

`Input()` and `Output()` are the process's streams: for a command, its
shell's console, or what `<` and `>` named on its line. They belong to
the process, and a program never closes them. `SelectInput` and
`SelectOutput` put others in their place and answer the old ones, to be
put back; `SelectError` and `ErrorOutput` set and give an error stream,
where `PrintFault` writes when there is one, else to `Output()`. The
shell runs every command with its console as the error stream, so a
command's errors stay on the console when `>` sends its output to a
file, or to NIL:. `*>` sends them elsewhere, as `>` does the output, and
`*>>` adds them to the end of a file:

```
Copy >NIL: a b          ; nothing printed but the errors
Copy >NIL: *>NIL: a b   ; nothing at all
Copy *>RAM:errors a b   ; the errors kept in a file
Copy *>>RAM:errors a b  ; and added to it
```

Like the others, `*>` counts only after a space and outside quotes, and
`*` before anything else - the console's name - is left as it is.
`Run` gives its background shell a handle of its own on the
console - the one its output was sent to, if that is a console - unless
its output goes to NIL:: `Run >NIL: x` runs the shell on NIL: with no
console at all, so nothing it runs, errors included, opens a window.
`IsInteractive` tells whether a handle is a console.

## Names and paths

Before a colon is a device, a volume or an assign; after it, a path
whose parts are separated by `/`. `DH0:c/Dir` starts at the root of the
device DH0:, `System:c/Dir` at the same root by the name of the volume
in it, `C:Dir` in the directory the assign C: stands for. `:c/Dir` starts
at the root of the current directory's volume, `c/Dir` in the current
directory, and `/Dir` in its parent, each further `/` one more level up.
`*` and `CONSOLE:` are the process's console, and `PROGDIR:` the
directory the running program was loaded from.

Names are UTF-8, compared without regard to case. A file's or
directory's name is at most `dos.name_max` (255) bytes, a whole path
`dos.path_max` (1024), and a device, volume or assign name
`dos.MAX_DEVICE_NAME` (30) characters. Every file system keeps a new
name as it is given and gives it back so; a name that is no UTF-8 -
`Gr\xFCn` in Latin-1 - is refused (`ERROR_INVALID_COMPONENT_NAME`).
FAT32 and exFAT keep names in UTF-16, a FAT32 short name in code page
437, as a PC writes them; a name longer than 255 bytes in UTF-8 is given
as its short name on FAT32 and on exFAT as a stand-in, cut with `=` and
four hex digits before its extension, which opens it.

| Name | What it is |
|---|---|
| `DH0:` | the flash disk's partition, volume `System` |
| `SD0:` | the card in the slot, FAT32, exFAT or posfs: made by sdcard.device, which `C:BindDrivers` starts at boot on a board with a slot, from the first card, and kept; a card with a RigidDiskBlock gets a drive per partition instead ([disks guide](rdb.md)) |
| `DU0:`, `DU1:`, ... | a USB stick, or a card reader's slot, FAT32, exFAT or posfs: made by usb/disk.device when the first one is plugged in, and kept; a stick with a RigidDiskBlock gets a drive per partition instead ([USB guide](usb.md#sticks-and-card-readers)) |
| `RAM:` | a file system in memory, volume `Ram Disk` |
| `CON:`, `RAW:`, `AUX:` | [consoles](#consoles) |
| `PIPE:` | pipes: `PIPE:name` meets whoever opens the same name |
| `NIL:` | swallows what is written and reads as empty |
| `SYS:` | the partition the system started from |
| `C:`, `S:`, `DEVS:`, `HANDLERS:` | `SYS:c`, `SYS:s`, `SYS:devs`, `SYS:devs/handlers` |
| `LIBS:`, `FONTS:` | `SYS:libs` and `SYS:classes`; `SYS:fonts` |
| `ENV:`, `ENVARC:`, `T:`, `CLIPS:` | the running variables (`RAM:ENV`), the kept ones (`SYS:Prefs/Env-Archive`), work files (`RAM:T`), the clipboard's units (`RAM:Clipboards`) |

dos makes `SYS:`, `C:`, `S:`, `LIBS:`, `DEVS:` and `HANDLERS:` at boot;
`S:Startup-Sequence` makes the others.

The path calls work on strings and send no packet. `AddPart(dirname,
filename, size)` adds a name to a path in the caller's buffer of `size`
bytes, with a `/` where one is needed - `SYS:c` and `Dir` make
`SYS:c/Dir` - and a name with a colon replaces the path. `FilePart`
points at a path's last part, `PathPart` at where its directory part
ends, `SplitName` takes a path apart a part at a time, and `ParsePath`
splits off the device or volume into a `ParsedPath`.

The current directory is a lock. `CurrentDir(lock)` makes `lock` the
process's current directory and answers the one before. Neither is
copied or unlocked: the caller puts the old one back with another
`CurrentDir`, and unlocks its own once it is no longer current.
`NameFromLock` writes any lock's full name, volume first
(`Ram Disk:notes`); `GetCurrentDirName` gives the shell's name for its
current directory.

## Locks and directories

A lock holds on to a file or directory without opening it.
`Lock(name, SHARED_LOCK)` lets others lock it too; `EXCLUSIVE_LOCK`
keeps them out. The handler makes the lock, and `UnLock` gives it back,
once for every lock. `DupLock` makes another shared lock on the same
object, `ParentDir` one on the directory it is in (null at the root),
and `SameLock` tells whether two locks are on one object or one volume.

`CreateDir(name)` makes a directory and answers an exclusive lock on
it, to be unlocked. `DeleteFile(name)` deletes a file or an empty
directory, `Rename(from, to)` renames or moves within one volume
(`ERROR_RENAME_ACROSS_DEVICES` otherwise), and `SetProtection`,
`SetComment`, `SetFileDate` and `SetOwner` change the rest. Of the
`FIBF_*` protection bits the low four (`FIBF_DELETE`, `FIBF_EXECUTE`,
`FIBF_WRITE`, `FIBF_READ`) forbid what they name when set; `FIBF_SCRIPT`
marks a file the shell runs as a script. `Info(lock, &data)` fills an
`InfoData` about the volume: block counts, block size, state.

`CreateDirs(name, last)` makes every directory on a path that is not
there, from the volume down: with `last` false the directories a file
is to go into (`RAM:a/b/file` makes `RAM:a` and `RAM:a/b`), with it true
the last part too. `DeleteTree(name, flags, hook)` deletes a file, a
link, or a directory with all it holds, innermost first:

| Flag | |
|---|---|
| `DELF_KEEP` | the directory itself stays, emptied |
| `DELF_FORCE` | a delete-protected object's protection is taken off and it is deleted |
| `DELF_ONWARD` | an object that will not go is passed over and all else deleted; the answer is false at the end |

Without `DELF_ONWARD` it stops at the first object that will not go,
`IoErr()` saying why. Each name is deleted first, and only a directory
that is not empty is gone into: a soft link goes itself, never what it
names. The hook, when there is one, is called for every object once it
has been tried, with its name as the object and a `dos.DeleteMsg` - the
name and its `failure`, 0 when it went - as the message; an answer other
than 0 stops the walk (`ERROR_BREAK`). C:Delete's `ALL` names each object
from it and stops at Ctrl-C there; the desktop moves its progress bar.

```zig
fn deleted(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = object;
    const dl: *DosBase = @ptrCast(@alignCast(hook.data));
    const told: *const dos.DeleteMsg = @ptrCast(@alignCast(message));
    if (told.failure != 0) _ = dl.PrintFault(told.failure, told.name);
    return dl.CheckSignal(exec.SIGBREAKF_CTRL_C);
}

var hook: sdk.utility.Hook = .{ .entry = deleted, .data = dl };
if (!dl.DeleteTree("RAM:old", 0, &hook)) return dl.IoErr();
```

A directory's names are read a batch at a time under one lock, which is
let go before the first of them is deleted, and the directory is listed
again after each batch: no listing goes on over a name taken from it,
and a directory of a thousand on a network share is listed a few times,
not a thousand.

`Examine(lock, &fib)` fills a `FileInfoBlock` about the locked object.
On a directory, `ExNext` with the same lock and block then gives each
entry in turn, and false at the end, with `IoErr()`
`ERROR_NO_MORE_ENTRIES`.

| Field | Holds |
|---|---|
| `file_name` | the name, NUL-terminated |
| `dir_entry_type` | a directory (`ST_ROOT`, `ST_USERDIR`, `ST_LINKDIR`) where `dos.isDirectory` says so, a file below 0 (`ST_FILE`, `ST_LINKFILE`), or a soft link (`ST_SOFTLINK`) |
| `size`, `num_blocks` | its size in bytes and in blocks, 64-bit |
| `protection` | the `FIBF_*` bits |
| `date` | when it last changed, a `DateStamp` (`DateToStr` makes it text) |
| `comment` | up to 79 characters, NUL-terminated |

```zig
const dir = dl.Lock("SYS:c", dos.SHARED_LOCK) orelse return dos.RETURN_ERROR;
defer dl.UnLock(dir);
var fib: dos.FileInfoBlock = .{};
if (!dl.Examine(dir, &fib)) return dos.RETURN_ERROR;
while (dl.ExNext(dir, &fib)) {
    const kind: [*:0]const u8 = if (dos.isDirectory(fib.dir_entry_type)) "dir" else "file";
    _ = Printf(dl, "%s %s %lu\n", .{ @as([*:0]const u8, @ptrCast(&fib.file_name)), kind, fib.size });
}
if (dl.IoErr() != dos.ERROR_NO_MORE_ENTRIES) return dos.RETURN_ERROR;
```

`ExAll(lock, buffer, size, level, &control)` reads many entries per call
into the caller's buffer, as `ExAllData` records chained by `next`, with
the fields of the level asked for (`ED_NAME` up to `ED_OWNER`). It
answers true while more are to come, with `control.entries` records this
time. The `ExAllControl` starts cleared, keeps the place, and can choose
entries by a pattern (`match_string`, from utility.library's
`ParsePatternNoCase`) or a hook (`match_func`); `ExAllEnd` stops a
listing before its end. `C:test/ExAll DIR` lists a directory both ways,
with ExAll and with ExNext, and checks that they agree.

**A link** is another name. `MakeLink(name, dest, soft)` makes one
named `name`, where nothing has that name yet:

- A **soft link** (`soft` true, `dest` the address of a path, up to
  `dos.path_max` characters) holds the path and nothing else, and the
  path need not lead anywhere yet. A relative path is followed from the
  directory the link is in, so a link that moves takes it along.
- A **hard link** (`soft` false, `dest` the address of a lock) is the
  locked file under a second name on the same volume
  (`ERROR_RENAME_ACROSS_DEVICES` from another): either name opens it, and
  it stays until its last name is deleted. A directory takes none
  (`ERROR_OBJECT_WRONG_TYPE`).

Every call that takes a name follows a soft link wherever the name meets
one - `Lock`, `Open` and the others to its end, `DeleteFile`, `Rename`,
`CreateDir` and the setters up to their last part, which they act on
itself, so a link is deleted, renamed or protected as the link. A path
with a device part goes to that device, one that begins with a colon
from the root of the link's volume; after 16 links in one name the call
fails with `ERROR_TOO_MANY_LEVELS`. `ReadLink(port, lock, path, buffer,
size)` is the step dos takes for each, for a program that sends its own
packets.

A soft link is listed as `ST_SOFTLINK`, above 0 but no directory: code
that walks a tree asks `dos.isDirectory` and takes a link as a leaf, so
a link to a directory above it is no loop, and code that reads the files
of one directory opens a link as the file it leads to. `C:List` shows
`Link` for its size. `C:MakeLink FROM/A,TO/A,HARD/S,FORCE/S` makes soft
links, and hard ones with `HARD`; without `FORCE` it makes a soft link
only when `TO` is found from `FROM`'s directory. posfs keeps both kinds
([posfs guide](posfs.md#links)); a file system without links - the flash
disk, FAT, `RAM:` - answers `ERROR_ACTION_NOT_KNOWN`.

## Patterns

`MatchFirst(pattern, &anchor)` and then `MatchNext(&anchor)` find each
object a pattern names, one at a time; `MatchEnd` frees what the search
holds, whatever the last answer was. The pattern's device part is taken
as it stands; the rest is utility.library's pattern syntax (`#?` any
text, `?` one character, `(a|b)`, `~`, `[a-z]`; see the
[utility guide](utility.md#patterns)), matched without regard to case, one
directory level after another: `SYS:c/#?`, `RAM:#?/#?.txt`.

A pattern is read a character at a time, and one that is no UTF-8 does
not parse (`ERROR_BAD_TEMPLATE`). A name without wildcards comes back as
the pattern wrote it, and a name a wildcard found as the handler keeps
it. `C:test/Names DIR` makes, finds, matches and deletes names past
ASCII - a letter past Latin-1, the euro sign, Greek, an emoji, an
umlaut - in a directory of its own under DIR, checks that a name in
Latin-1 is refused, and says which steps of each passed; with `KEEP`
it leaves them there, to be looked at in a drawer or a listing.

The `AnchorPath` is the search's state, cleared before `MatchFirst`
apart from three fields. `break_bits` are signals that stop the search
with `ERROR_BREAK`. `strlen` is the size of a buffer that follows the
AnchorPath directly in memory, for each entry's full path; with 0 there
is none, and `info.file_name` is the name alone, in the directory of
`last.lock`. `APF_DODIR` set in `flags` makes the next `MatchNext` go
into the directory it has found, which comes once more, with
`APF_DIDDIR` set, when it is done. `APF_ITSWILD` says whether the
pattern had a wildcard.

Each answer is 0, with the entry in `info`, or an error:
`ERROR_NO_MORE_ENTRIES` at the end, or a plain name's own error
(`ERROR_OBJECT_NOT_FOUND`) when it is not there. After
`ERROR_BUFFER_OVERFLOW` (the path was cut to fit) the search goes on;
any other error ends it.

```zig
const Anchor = extern struct {
    ap: dos.AnchorPath = .{},
    path: [dos.path_max]u8 = @splat(0), // right after the AnchorPath
};

var anchor: Anchor = .{};
anchor.ap.strlen = anchor.path.len;
anchor.ap.break_bits = exec.SIGBREAKF_CTRL_C;
var rc = dl.MatchFirst("RAM:#?.txt", &anchor.ap);
while (rc == 0) : (rc = dl.MatchNext(&anchor.ap)) {
    if (anchor.ap.info.dir_entry_type < 0) _ = Printf(dl, "%s\n", .{@as([*:0]const u8, @ptrCast(&anchor.path))});
}
dl.MatchEnd(&anchor.ap);
if (rc != dos.ERROR_NO_MORE_ENTRIES) _ = dl.PrintFault(rc, "RAM:#?.txt");
```

### Text in files: C:Search

`C:Search FROM/M,SEARCH/A,ALL/S,NONUM/S,QUIET/S,QUICK/S,FILE/S,PATTERN/S,REGEXP/S`
prints the lines of files that hold a text, each after its number, under
each file's name, indented by its depth. SEARCH is found without regard
to case, by Unicode's simple case folding: alone it is a text, found
anywhere in a line; with `PATTERN` a pattern as above, found anywhere in
a line; with `REGEXP` a regular expression with ECMAScript's `u` flag
([regular expressions](programs.md#regular-expressions)), whose `^` and
`$` are the line's ends and whose `(?-i:...)` matches part of it with
case - regexp.library is opened only then, and where it is not on the
disk `REGEXP` says so. FROM names files, directories and patterns, and
without it Search reads the current directory, with SEARCH's keyword
then (`Search SEARCH text`), since a word alone fills FROM; a directory
FROM names is searched, `ALL` goes into every one below. `QUIET` prints
only the names of the files that hold SEARCH, with their paths, `QUICK`
each name over the last on one line as it is searched, and `FILE`
matches SEARCH against the names instead - a pattern the whole name
matches, or an expression found in it. With its input redirected, by
`<` or a pipe, Search reads that instead
(`SEARCH/A,PATTERN/S,NONUM/S,REGEXP/S`); NIL:, the input of a command
started in the background, is not read.

A line longer than 1024 bytes is searched in pieces that overlap by half,
a NUL ends a line as a newline does - so the texts in a program are
found too -, a carriage return before a newline is left off, and a
control character is printed as a dot. In quotes `*` is the shell's
escape, so an expression's star is `**` there, and `*N` a newline, which
a line has at either side for a text or a pattern. Ctrl-C stops the
search and Ctrl-D leaves the file being read. Search ends with 0 when it
found SEARCH, 5 when it did not and 20 on an error.

```
Search S: assign
Search Work:src "fn \w+\(" REGEXP ALL
Search SYS: #?.catalog FILE ALL
List C: | Search "^\S**info\b" REGEXP NONUM
```

## Command arguments

A command reads its arguments with `ReadArgs(template, &argv, null)`.
The template lists the items, separated by commas, each a keyword with
its options:

| Option | The item is |
|---|---|
| none | a word, by its place on the line or after its keyword |
| `/A` | required |
| `/K` | given only after its keyword: `TO RAM:x` |
| `/S`, `/T` | a switch, the keyword alone; a toggle, `YES`, `NO`, `ON` or `OFF` after it |
| `/N` | a number |
| `/M` | any number of words |
| `/F` | the rest of the line, as it stands |
| `=` | an alias: `Q=QUIET/S` |

Each item has one pointer-sized slot in `argv`, set by the caller to its
default, which an item not given keeps. A slot holds a string, the
address of an `i32` (/N), `DOSTRUE` or 0 (/S, /T), or the address of a
null-terminated array (/M). `dos.rdargs` reads them: `string(slot)` and
`number(slot)` answer null for an item not given, `multi(slot)` the
strings of a /M. They live in memory ReadArgs allocated, so `FreeArgs`
comes after the last use of a slot.

```zig
const template = "FROM/M/A,TO/K,LINES/K/N,QUIET/S";
var argv: [4]usize = @splat(0);
const rda = dl.ReadArgs(template, &argv, null) orelse {
    _ = dl.PrintFault(dl.IoErr(), "Head");
    return dos.RETURN_FAIL;
};
defer dl.FreeArgs(rda);
const lines: i32 = rdargs.number(argv[2]) orelse 10;
const quiet = argv[3] != 0;
for (rdargs.multi(argv[0])) |name| {
    if (!quiet) _ = Printf(dl, "%s: %d lines\n", .{ name, lines });
}
```

The shell hands a command the rest of its line as the first bytes of
`Input()`, and ReadArgs reads it from there; `GetArgStr()` is the line
itself. A command that cuts its arguments from the line itself, as a C
program's `argv` is cut, calls `DropArgStr(Input())` so that it does not
read them a second time as its input. A lone `?` prints the template and
reads the line again. With
`FROM/M,TO/A` the last word fills `TO` when no `TO` keyword came, so
`Copy a b RAM:` reads as it looks. To parse text of its own, a program
passes an `RDArgs` from `AllocDosObject(DOS_RDARGS)` with the text in
its `source` (a `CSource`). The commands in `src/disk/c/` all start this
way: a `template` constant, an `arg_<name>` constant for each slot, and
`PrintFault` with the command's name when ReadArgs fails.

## Errors, return codes and Ctrl-C

A call that fails answers null, false or -1 and leaves the reason in
`IoErr()`, an `ERROR_*` code from `sdk/libs/dos/dos.zig`. Many calls
that succeed set it too - every packet's second result lands there - so
it is read right after the call it belongs to. `SetIoErr` sets it, for
the shell to see once the command has returned. `Fault(code, header,
buffer, len)` writes a code's text into a buffer; `PrintFault(code,
header)` writes it with a newline (`RAM:x: object not found`) to the
error stream, or to `Output()` when there is none, and leaves `IoErr()`
at the code.

The texts are in the default locale's language once one is set
(`RAM:x: Objekt nicht gefunden`), and `DateToStr` and `StrToDate` write
and read its words; `dos.FORMAT_DEF` is the country's short date and
time ([locale guide](locale.md#dos-in-the-default-locale)).

A command returns `RETURN_OK` (0) when it is done, `RETURN_WARN` (5)
when it is done with something to say - nothing matched, Ctrl-C stopped
it - `RETURN_ERROR` (10) when it failed, and `RETURN_FAIL` (20) when it
could not run at all. The shell keeps the code in the local variable
`RC` and `IoErr()` in `Result2`, and a script stops at a code at or above
the shell's fail level (`FailAt`, 10 to start with).

Ctrl-C typed at a console raises `exec.SIGBREAKF_CTRL_C` in the process
that last read from it and the one that last wrote to it; Ctrl-D to
Ctrl-F raise the other three. `CheckSignal(mask)` answers which have
come and clears them, without waiting. A long loop asks once a round:

```zig
if (dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) {
    _ = dl.PrintFault(dos.ERROR_BREAK, null); // "***Break"
    return dos.RETURN_WARN;
}
```

From another shell, `C:Break PROCESS/N,NAME/K,ALL/S,C/S,D/S,E/S,F/S`
raises them in another process: the one with a CLI number - the one
`Run` prints as `[CLI 3]` - or every one whose command matches the
pattern `NAME`, as it was started or without its path (`Break NAME
Copy`). Ctrl-C without a letter, all four with `ALL`. A number or a name
no process has returns `RETURN_WARN`, so a script that stops a job that
has ended goes on.

`C:Status PROCESS/N,FULL/S,TCB/S,CLI=ALL/S,COM=COMMAND/K` lists the CLI
processes and the command each one runs; `COMMAND` prints only the
numbers of those running it, a line each, which `Break` reads with `?`:

```
Status >T:job COMMAND=Copy
Break <T:job >NIL: ?
```

The command is the CLI's name for it (`SetProgramName`), which the
shell sets while a command runs and empties when it ends: a shell
waiting at its prompt runs none.

## Processes

`CreateNewProc(tags)` starts a process running a `TaskFn`,
`fn (sys: *ExecBase) callconv(.c) void`:

| Tag | Gives |
|---|---|
| `NP_Entry` | the function; required |
| `NP_Name`, `NP_Priority` | its name, copied (default `New Process`); its priority (default the caller's) |
| `NP_StackSize` | its stack in bytes (default 16 KiB on the 32-bit chips, 32 KiB on the 64-bit ones; at least 1024) |
| `NP_UserData` | a pointer it finds as `FindTask(null).?.user_data` |
| `NP_Input`, `NP_Output`, `NP_Error` | its streams (default none), the first two closed at its end unless `NP_CloseInput`, `NP_CloseOutput` say false |
| `NP_CurrentDir`, `NP_HomeDir` | locks it takes over (default copies of the caller's) |
| `NP_Cli` | a CLI of its own, with the caller's prompt and command path |
| `NP_Affinity` | the core it keeps to, counted from 0, or `exec.ANY_CORE` for whichever is free |
| `NP_EndMsg`, `NP_HoldLibrary` | a message replied once it is gone; a library open count dos closes after its code has returned |

**The code a process runs must stay loaded until the process is gone.**
The shell unloads a program when it returns, so a program that starts a
process on one of its own functions waits for that process first:
`NP_EndMsg` has a message replied once nothing runs on the process's
stack any more ([When the code goes](programs.md#when-the-code-goes)).

```zig
const Job = struct { done: u32 = 0 };

fn worker(sys: *ExecBase) callconv(.c) void {
    const job: *Job = @ptrCast(@alignCast(sys.FindTask(null).?.user_data.?));
    job.done += 1; // the work
}

// In _program_entry:
const port = sys.CreateMsgPort() orelse return dos.RETURN_FAIL;
defer sys.DeleteMsgPort(port);
var ended: exec.Message = .{ .reply_port = port };
var job: Job = .{};
_ = dl.CreateNewProc(&[_]TagItem{
    .{ .tag = dos.NP_Entry, .data = @intFromPtr(&worker) },
    .{ .tag = dos.NP_Name, .data = @intFromPtr("worker") },
    .{ .tag = dos.NP_UserData, .data = @intFromPtr(&job) },
    .{ .tag = dos.NP_EndMsg, .data = @intFromPtr(&ended) },
    .{},
}) orelse return dos.RETURN_FAIL;
_ = sys.WaitPort(port); // the worker is gone, and its code may go
_ = sys.GetMsg(port);
```

## Running commands and shells

`SystemTagList(command, tags)` runs a command line in a new shell
process, with everything the shell does to a line - the command path,
`<` and `>`, pipes, variables - and waits for it. It answers the last
return code, with `IoErr()` its `Result2`, or -1 when the shell could
not start. `SYS_Input` and `SYS_Output` give the shell's streams
(default the caller's), `SYS_Window` a console name opened once for both
directions, `SYS_UserShell` the resident `shell` rather than
`BootShell`, and `SYS_Asynch` returns at once with the new CLI's number,
the shell closing its streams at its end. `CreateNewProc`'s tags pass on.
`SystemTagList("Copy RAM:a TO RAM:b", null)` runs one line; a null
command is an interactive shell:

```zig
// A shell of its own, in a window, running on after the call returns.
const number = dl.SystemTagList(null, &[_]TagItem{
    .{ .tag = dos.SYS_Window, .data = @intFromPtr("CON:40/40/600/300/Work/CLOSE") },
    .{ .tag = dos.SYS_UserShell, .data = 1 },
    .{ .tag = dos.SYS_Asynch, .data = 1 },
    .{},
});
if (number < 0) _ = dl.PrintFault(dl.IoErr(), "NewShell");
```

`Execute(command, input, output)` runs a command in a new shell that
then reads more commands from `input`. `RunCommand(code, stack_size,
args, length)` runs a command's code on the calling process instead, on
a stack of its own, its argument line ending in a newline; it is how the
shell runs every command. `LoadSeg(name)` loads a program file, whose
first segment's `entry` is the program's `_program_entry`, and
`UnLoadSeg` frees it:

```zig
const seg = dl.LoadSeg("C:Type") orelse return dos.RETURN_FAIL;
defer dl.UnLoadSeg(seg);
const entry = seg.entry orelse return dos.RETURN_FAIL;
const code = dos.SegCode{ .command = @ptrCast(@alignCast(entry)) };
const line = "S:Startup-Sequence\n";
if (dl.RunCommand(&code, dos.CLI_DEFAULT_STACK, line, line.len) == -1) return dos.RETURN_FAIL;
```

The shell looks for a command first among dos's resident segments,
where `Resident` puts one it has loaded; `AddSegment`, `FindSegment`
and `RemSegment`, under `LockSegmentList`, keep that list. Then for a
file where the name says, or for a plain name in the command path and
`C:`: a program it loads runs with the directory it was loaded from as
the process's home directory, which `PROGDIR:` names
(`GetProgramDir`); a script - a file with its script bit - runs through
`Execute`, with its directory as the home directory when it was found in
the path. A resident command runs with the shell's own.

### Starting a program with files

A launcher - the desktop, a program that opens a file in another - runs
the program as a shell runs one, with the files twice over: on its
command line, each full name quoted, for `ReadArgs`; and as pairs of a
lock and a name, for a program that wants locks. The pairs are
`WBArg`s, the program itself first: a file is a lock on the drawer it
is in and its name, a drawer or a volume a lock on itself and an empty
name.

```zig
// MultiView with RAM:Notes.txt: the line, then the shell that runs it.
var line: [512]u8 = undefined;
var at = dos.rdargs.quote(&line, "SYS:Programs/MultiView").?;
line[at] = ' ';
at += 1;
at += dos.rdargs.quote(line[at..], "RAM:Notes.txt").?;
line[at] = 0;

const pairs = [_]dos.WBArg{
    .{ .lock = programs, .name = "MultiView" }, // locks the launcher holds
    .{ .lock = ram, .name = "Notes.txt" },
};
const output = dl.Open("CON:40/60/560/240/MultiView/AUTO/CLOSE/WAIT", dos.MODE_NEWFILE);
const rc = dl.SystemTagList(@ptrCast(&line), &[_]TagItem{
    .{ .tag = dos.SYS_Asynch, .data = 1 },
    .{ .tag = dos.SYS_Input, .data = @intFromPtr(dl.Open("NIL:", dos.MODE_OLDFILE)) },
    .{ .tag = dos.SYS_Output, .data = @intFromPtr(output) },
    .{ .tag = dos.NP_StackSize, .data = 32768 },
    .{ .tag = dos.NP_ArgList, .data = @intFromPtr(&pairs) },
    .{ .tag = dos.NP_NumArgs, .data = pairs.len },
    .{ .tag = dos.NP_ExitCode, .data = @intFromPtr(&ended) }, // hear of its end
    .{},
});
```

`dos.rdargs.quote` writes a name as `ReadArgs` reads it back whole -
blanks, quotes (`*"`), stars (`**`), line ends (`*N`). The output
console with `AUTO` opens its window only when the program prints, and
`WAIT` keeps it until it is closed; a console nothing reads gets no
banner. `NP_StackSize` is the stack the program runs on. CreateNewProc
copies the pairs, each lock duplicated, so the launcher keeps and frees
its own; the copy is the process's until it ends. The program reads
them with `GetArgList`, beside `GetArgStr`'s line:

```zig
var count: u32 = 0;
if (dl.GetArgList(&count)) |files| {
    for (files[1..count]) |file| {
        const old = dl.CurrentDir(file.lock);
        defer _ = dl.CurrentDir(old);
        // file.name, opened in the drawer it is in
    }
}
```

A program started from a shell has none, and every program reads its
line with `ReadArgs` either way. `C:test/Launch TOOL/A,FILES/M,STACK/K/N,PRI/K/N`
starts a program like this; `C:test/EchoArgs` prints what it was given.

## Variables

A local variable belongs to a process: a shell's own, copied to each
process started from it (`NP_CopyVars`). A global one is a file in
`ENV:`, which every process sees; a name with a `/` is a file in a
directory there (`Sys/loglevel`). `ENVARC:` holds the globals that last
past a restart, and `S:Startup-Sequence` copies it into `RAM:ENV` at
boot and assigns `ENV:` there.

`GetVar(name, buffer, size, flags)` finds the local variable first, then
the global one (only one of them with `GVF_LOCAL_ONLY` or
`GVF_GLOBAL_ONLY`); a text value is cut at a newline and ended with a
NUL, and the answer is its length, or -1. `SetVar(name, value, size,
flags)` sets a local variable, or with `GVF_GLOBAL_ONLY` the file in
`ENV:`, and with `GVF_SAVE_VAR` the one in `ENVARC:` as well; a size of
-1 counts a string. `DeleteVar` deletes one, and `FindVar` answers a
local one's `LocalVar`. The low byte of `flags` is the type: `LV_VAR`, or
`LV_ALIAS` for the shell's aliases.

```zig
_ = dl.SetVar("Editor", "Notepad", -1, dos.LV_VAR | dos.GVF_GLOBAL_ONLY | dos.GVF_SAVE_VAR);
var value: [64]u8 = undefined;
if (dl.GetVar("Editor", &value, value.len, dos.LV_VAR) >= 0) {
    _ = Printf(dl, "Editor is %s\n", .{@as([*:0]const u8, @ptrCast(&value))});
}
```

In the shell, `Set`, `Get` and `Unset` work on local variables;
`Setenv`, `Getenv` and `Unsetenv` on global ones.

## Being told of a change

A program that keeps something a file says - a setting in `ENV:` or
`ENVARC:` - can be told when the file changes, instead of reading it
again and again. It fills in a `dos.notify.NotifyRequest` and hands it
to `StartNotify`; the request is the program's, and stays where it is
until `EndNotify`.

```zig
const notify = dos.notify;
var request: notify.NotifyRequest = .{
    .name = "ENVARC:Sys/net/hostname",
    .flags = notify.NRF_SEND_MESSAGE,
    .port = port,
};
if (!dl.StartNotify(&request)) return; // IoErr(): the handler cannot watch
defer dl.EndNotify(&request);
while (true) {
    _ = sys.WaitPort(port);
    while (sys.GetMsg(port)) |message| {
        sys.ReplyMsg(message); // a NotifyMessage; its `request` says which
        // ... read the file again
    }
}
```

- **How it is told**: `NRF_SEND_MESSAGE` puts a `NotifyMessage` on
  `port` - `class` `NOTIFY_CLASS`, `code` `NOTIFY_CODE`, `request` the
  request - which the program replies; `NRF_SEND_SIGNAL` signals `task`
  with `signal_number`, for a program that only needs to know that
  something changed. With `NRF_WAIT_REPLY` no second message comes while
  one is out, and a change meanwhile is told once it is replied.
  `NRF_NOTIFY_INITIAL` tells once at the start when the object is there.
- **What is a change**: a file - a handle that wrote to it closed (not
  each write, so a file half written is never reported), deleted,
  renamed away or onto, its protection, comment, date or owner set. A
  directory - an entry in it made, deleted, renamed, or closed after
  writing.
- **A name that is not there yet** is watched until it appears; a watch
  follows the object it found until that is deleted or renamed, and then
  waits for the name again.
- **Where**: dos writes the handler's own path into `full_name` - an
  assign's directory written out, so `ENV:Sys/x` is `Ram Disk:ENV/Sys/x` -
  and the handler keeps the request. RAM:, the flash file system and
  fat-handler watch, so `ENV:`, `ENVARC:` and the cards in `SD0:` can be
  watched; `StartNotify` fails with `ERROR_ACTION_NOT_KNOWN` on a handler
  that does not. Of a multi-directory assign, the first directory is
  watched.
- **A card** taken out lets go of what its watches found; the card put
  back - or another with the same volume name - finds their names again
  and tells each watcher. A name given on the device (`SD0:Work`)
  is watched on whichever card is in.
- **The end**: `EndNotify` takes back the request's messages still on the
  port; reply the ones already taken, before or after.

`C:test/Notify NAME/M` watches names and prints each change.
bsdsocket.library watches `ENVARC:Sys/net/hostname` this way, so a new
name in the file is in force at once.

## Record locks

Programs that share a file - a database, a log several of them write
into - keep each other off parts of it with record locks: a range of
the file's bytes, locked through an open handle, shared or exclusive.
The locks are cooperative. They keep out other record locks, not `Read`
or `Write`, so every program that works on the file locks before it
does.

```zig
const record = dos.record;
// Bytes 512 to 1023 to this handle alone, waiting up to two seconds.
if (!dl.LockRecord(fh, 512, 512, record.REC_EXCLUSIVE, 2 * 50)) return; // IoErr(): ERROR_LOCK_TIMEOUT
defer _ = dl.UnLockRecord(fh, 512, 512);
// ... read the record, change it, write it back
```

- **The modes**: `REC_EXCLUSIVE` keeps every other handle's locks off
  the bytes, `REC_SHARED` only the exclusive ones, so readers share a
  range and a writer has it alone. A handle never stands in its own
  way: it may lock the same bytes again, in either mode.
- **Waiting**: a lock that cannot be had at once waits up to its
  timeout, in ticks of 1/50 s, for the bytes to come free, and fails
  with `ERROR_LOCK_TIMEOUT` when the time runs out; a timeout of 0 fails
  at once. `REC_EXCLUSIVE_IMMED` and `REC_SHARED_IMMED` never wait, and
  fail with `ERROR_LOCK_COLLISION`. Locks that wait are tried again, in
  the order they asked, each time bytes come free.
- **Giving back**: `UnLockRecord` takes the offset and length the lock
  was made with (`ERROR_RECORD_NOT_LOCKED` for any other range) and
  gives back one lock. Closing the handle gives back every lock it still
  holds, and a lock it still waits for fails with `ERROR_INVALID_LOCK`.
- **Offsets and lengths** are `u64` on every machine. A range may lie
  past the end of the file, and one that would end past the last offset
  a `u64` can say runs to the end.
- **Several at once**: `LockRecords` takes an array of
  `dos.record.RecordLock` - handle, offset, length, mode - that ends at
  an entry without a handle, and locks them in its order, each with the
  timeout. When one fails, those before it are given back, and `IoErr()`
  says why. `UnLockRecords` gives back every record of the same array.
  Programs that lock records in the same order never wait on each other
  in a circle.

```zig
const records = [_]record.RecordLock{
    .{ .fh = index, .offset = 0, .length = 64, .mode = record.REC_SHARED },
    .{ .fh = data, .offset = at, .length = size },
    .{},
};
if (!dl.LockRecords(&records, 50)) return; // none of them held
defer _ = dl.UnLockRecords(&records);
```

RAM:, the flash file system and fat-handler keep record locks; on a
handler that does not, `LockRecord` fails with `ERROR_ACTION_NOT_KNOWN`.
`C:test/Records FILE` tries each case on a file and prints every step.

## The device list and assigns

dos keeps one list of names. Each node is a `DosList`: its `name`
without the colon; its `type`, a device (`DLT_DEVICE`, a handler and
what it serves), a volume (`DLT_VOLUME`, a disk that is in) or an assign
(`DLT_DIRECTORY`, `DLT_LATE`, `DLT_NONBINDING`); its handler's port in
`task`, null until the handler runs; and the part for its kind in
`misc`.

Assigns are made with calls of their own. `AssignLock("WORK", lock)`
makes `WORK:` an assign to a locked directory and keeps the lock - on
failure it stays the caller's, to unlock - and a null lock removes the
assign. `AssignLate(name, path)` locks the path the first time the
assign is used, `AssignPath` looks it up every time. `AssignAdd` and
`RemAssignList` give a name one directory more or less, and a name with
several, as `LIBS:` has, is looked for in each in turn.

`LockDosList(flags)` locks the list for the kinds named (`LDF_DEVICES`,
`LDF_VOLUMES`, `LDF_ASSIGNS`, or `LDF_ALL`) with exactly one of
`LDF_READ` and `LDF_WRITE`, and answers the start for `FindDosEntry` (by
name) and `NextDosEntry` (the next node of those kinds);
`UnLockDosList` with the same flags lets it go. The list is held
briefly: what is wanted is copied, and printed once the list is let go,
as `C:Info` does, since a write to a console can wait.

```zig
const flags = dos.LDF_VOLUMES | dos.LDF_READ;
const list = dl.LockDosList(flags) orelse return dos.RETURN_FAIL;
const mounted = dl.FindDosEntry(list, "System", dos.LDF_VOLUMES) != null;
dl.UnLockDosList(flags);
if (!mounted) return dos.RETURN_WARN;
```

A node of a program's own is made with `MakeDosEntry(name, DLT_DEVICE)`,
filled in (`misc.handler.handler` the handler's name, its `stack_size`,
`priority` and `startup`) and put on the list with `AddDosEntry`, which
locks the list itself; `C:net/ShellServer` adds a console on
telnet.device that way for each session. `RemDosEntry` takes a node off,
with the list held for `LDF_WRITE`, and `FreeDosEntry` frees it.

**A handler never waits for the device list while it serves a packet.**
A program may hold the list while it sends packets: `C:Info` holds it as
it asks each handler for `ACTION_DISK_INFO`. A handler that waited for
the list there would never get it, and the program would never get its
answer. A handler that changes a node of its own - a volume that comes
or goes - takes the list with `AttemptLockDosList`, which answers null
rather than wait, and makes the change later when it cannot have it. A
volume node that locks still point at stays on the list, with no handler
behind it, until the last of those locks is gone.

## Handlers and packets

A handler is a process that answers the packets for the names of its
node, started by dos the first time one of them is used. Its code is,
in this order:

1. **The code the drive's partition table brings**, when the node has
   it (`misc.handler.file_sys`, a `FileSysEntry`): a file system kept in
   the table that is newer than the ROM's handler for its DosType, or for
   one the ROM has none for ([disks guide](rdb.md)). dos loads it once,
   under a lock of its own, the first time a drive of it starts; every
   drive with the same entry then runs that code, which stays for the
   system's life. Code that does not load is freed, and the node's
   handler name is tried instead.
2. **Among dos's resident segments**, by the last part of the node's
   handler name: the ROM's handlers (`nil-handler`, `ram-handler`,
   `con-handler`, `flashfs-handler`, `pipe-handler` in the ROM of the
   64-bit machines, and `fat-handler` in the ROM of a machine that
   starts from its card).
3. **As a file**: a name with a path from that path, as a MountList's
   `Handler = DH0:devs/handlers/posfs-handler` gives it, and a bare name
   from `HANDLERS:`, where `fat-handler` and `posfs-handler` are, and
   `pipe-handler` on the boards with a flash -
   unloaded again when the last process running it ends.

A `DosPacket` carries an `action` (a `dos.ActionCode`: `.findinput`,
`.read`, `.locate_object`, `.disk_info`, ...) and up to seven arguments
(`args`, raw or through the typed views of `PacketArgs`). It comes back
with `res1`, the call's answer, and `res2`, which becomes the caller's
`IoErr()`; each call's BEHAVIOR in the reference names the packet it
sends. The arguments are machine words, but a position is 64 bits
everywhere: `.seek` and `.set_file_size` carry it in `args.seek`
(`SeekArgs`), which takes two words for it where a word is 32 bits, and
the handler writes its answer - the old position, the new size - into
the packet's `args.seek.answer` and replies `DOSTRUE`, or `DOSFALSE`
with the error in `res2`. `DoPkt(port, action, arg1, ..., arg5)` sends one and waits for
it - `C:Info` asks each handler for `.disk_info` so, with a node's `task`
as the port. `SendPkt` sends one without waiting, `WaitPkt` takes the
next one that reaches the process's port, `ReplyPkt(pkt, res1, res2)`
sends one back.

A handler's first packet is `ACTION_STARTUP`, with the name in
`args.raw[0]`, the node's `startup` in `args.raw[1]` and the node itself
in `args.raw[2]`. The handler puts its process's `msg_port` in the
node's `task` and replies, and from then on takes packets with `WaitPkt`
and answers each with `ReplyPkt` - `ERROR_ACTION_NOT_KNOWN` in `res2`
for an action it does not do. A file system also adds a `DLT_VOLUME`
node for the disk it serves.

A file system that watches answers `ACTION_ADD_NOTIFY` and
`ACTION_REMOVE_NOTIFY` (the request in `args.raw[0]`) with a
`dos.notify.Watchers`: it hands the watchers the node a request's
`full_name` names, or none, and tells them as nodes change, are made,
renamed or go (`changed`, `adopt`, `orphan`). A file system that keeps
nothing in memory for an object nobody holds - fat-handler - hands them
its key for the object instead, holds that key while it is watched, and
has the watches waiting for a name look again with `settle` when an
entry is made or renamed and when a volume is mounted. The watchers send the
messages and take them back on a port of their own, which the handler
waits on beside its packets and empties with `collect`. `src/rom/handler/nil/nil.zig` is the
smallest whole handler, with the `exec.ResidentHandler` tag dos finds it
by; `src/disk/devs/handlers/fat/` is one that is loaded from `HANDLERS:`.

A file system that keeps record locks answers `ACTION_LOCK_RECORD`
(`args.lock_record`: the handle, the 64-bit offset and length, the mode
and the timeout - all seven slots where a word is 32 bits) and
`ACTION_FREE_RECORD` (`args.free_record`) with a `dos.record.Records`.
It hands the table the packet, the object the handle has open, and
something that is the handle's alone while it is open - the handler's
own lock behind it - and calls `release` with that when the handle is
closed. A lock that cannot be had at once keeps its packet: `lock`
answers `.waiting`, the handler leaves the packet unanswered, and the
table replies it when the bytes come free or the time runs out. The
timers of the waits come back on a port of the table's, which the
handler waits on beside its packets and empties with `collect`.

A file system that lists a directory itself answers
`ACTION_EXAMINE_ALL` (`args.examine_all`: the lock, the buffer and its
size, the level and the `ExAllControl`) and `ACTION_EXAMINE_ALL_END`.
It fills a `FileInfoBlock` per entry as for `ACTION_EXAMINE_NEXT` and
packs it with `dos.exall.pack`, so its records come out as those of a
listing dos makes. It keeps its place in `control.last_key`, tries
`match_string` before packing (utility's `MatchPatternNoCase`) and
`match_func` after (`CallHookPkt`, with the level and the record),
takes back the room of an entry either leaves out, answers
`ERROR_BUFFER_OVERFLOW` when not even one record fits, and sets
`last_key` to 0 at the end and at `ACTION_EXAMINE_ALL_END`. A handler
that answers `ERROR_ACTION_NOT_KNOWN` gets the listing made for it by
dos, from `ACTION_EXAMINE_OBJECT` and `ACTION_EXAMINE_NEXT`.

A file system with links answers `ACTION_MAKE_LINK` (`args.make_link`:
the directory, the name, the lock or the path, `LINK_HARD` or
`LINK_SOFT`) and `ACTION_READ_LINK` (`args.read_link`: the directory,
the name, the buffer and its size). A packet whose name meets a soft
link - before its last part, or at its end for a packet that gives a
lock or a handle - answers `DOSFALSE` with `ERROR_IS_SOFT_LINK`, and dos
sends `ACTION_READ_LINK` with the same directory and name. The handler
answers the link's path with what of the name came after the link added
behind it, NUL-terminated in the buffer, and its length in `res1`; -1
with the error in `res2`, or -2 when the buffer is too small. dos takes
the answer as a name from the same directory on the same handler, from
the volume's root when it begins with a colon, or on another device when
it has a device part, and sends the packet again.

**A handler's own packets** - what only it does - take the action
numbers just past its DosType: `ID + 1`, `ID + 2`, ... (posfs's are
`ID_POSFS_DISK + n`, in `dos.posfs.packets`). No list of them is kept
anywhere, and none is needed: every other handler answers such a number
`ERROR_ACTION_NOT_KNOWN`. A program sends one only to a drive whose
`.disk_info` gives that `disk_type`. Its structure goes in `args.raw[0]`
and starts with its own size, which the program sets: the handler reads
and fills only as many bytes as the size says, so a program built against
a shorter structure keeps working with a handler that has grown it.

## Disks at boot

dos does not look for disks. A disk's driver reads its RigidDiskBlock
and makes a device node per partition with expansion.library's
`MakeDosNode`, named as the partition says and with the handler its
DosType asks for (`FLS\0` flashfs-handler, `POS\0` posfs-handler, `MSD`
and `MSH` fat-handler), and
hands it over with `AddBootNode`. `flash.device` does this at cold
start, before dos is up - on a RISC-V 64 machine over the disk image in
RAM - and so does sdcard.device on a machine whose ROM holds it, the
VisionFive 2, for the card in its slot. expansion.library keeps the
nodes until dos's init takes them in with `EnterBootNodes`; a node
handed over later goes on the list at once. dos then makes `SYS:` a
late assign to the bootable partition with the highest boot priority,
`C:`, `S:`, `LIBS:`, `DEVS:` and `HANDLERS:` late assigns to its
directories, and starts the first shell, in a console window, reading
`S:Startup-Sequence` - which ends by starting the desktop and closing
that window.
`Mount` puts a device on the list from its entry in `DEVS:MountList`.
The card slot needs none: `C:BindDrivers`, in the startup-sequence,
starts the block devices for the board's hardware - sdcard.device on a
board with a slot, nvme.device on the RISC-V 64 disk - and a device that
starts makes its drives from the first medium in it, as usb/disk.device
does for a stick. A board that has sdcard.device in the ROM, to start
from its card (the VisionFive 2), hands the partitions of the card's
RigidDiskBlock to dos at cold start; opened by `C:BindDrivers`, the
device makes `SD0:` for a card without one. nvme.device in the ROM does
the same for an SSD's (the VisionFive 2, QEMU's virt machines, which
start from one). [Disks and
partitions](rdb.md) has the partition table and how to change it.

**A handler works on what its startup message names**, and on nothing
else: the device, the unit and the flags it opens it with, and in the
DosEnvec the blocks that are the drive - `LowCyl` to `HighCyl`, or the
whole medium when both are 0, so a card of any size needs no geometry -
and the DosType, which says what is in them. It finds nothing out for
itself: a partition is a drive because its node says so, and a medium
that does not hold what the DosType says is not a DOS disk. A FAT
drive's DosType says it in its first three bytes: `MSD` for a drive
that is the volume itself, from its first block, and `MSH` for one that
begins with a partition table, whose first FAT partition is the volume -
a card or a stick as it is sold. Its last byte is the format a format
writes (`sdk.dos.fat`): 0 FAT32 up to 32 GiB and exFAT past that, 1
FAT32, 2 exFAT. A posfs drive's is `POS\0` for a drive that is the
volume, and `POS\1` for one that begins with a partition table, whose
first partition of type 0x7F is the volume (`sdk.dos.posfs.table`).

`Relabel(drive, name)` - and `C:Relabel DRIVE/A,NAME/A` - gives a volume
a new name, which its handler writes where its format keeps one: the
flash disk's root record, a FAT card's label in upper case and at most
eleven characters, an exFAT card's label as written. The volume's node
keeps its place on the device list and takes the new name, so a lock
on the volume names it by that at once. A handler that does this gives
its node the name with `dos.volumename.VolumeName`, after the packet is
answered and only when the device list can be had at once.

**A drive is formatted** inhibited: `Inhibit(drive, true)` has its
handler put what it holds in memory on the medium and keep off it -
every packet but those that give a lock or a file back answered
`ERROR_NOT_A_DOS_DISK`, and Info saying `ID_BUSY_DISK` - and
`Inhibit(drive, false)` lets it read the medium again, as it finds it.
Inhibits nest, and the first is refused with `ERROR_OBJECT_IN_USE` while
a file on the drive is open for writing. `Format(drive, name,
dos_type)` then has the handler write a fresh volume over the drive's
area, named `name` (null for none on FAT, `Empty` on the flash disk), in
the format `dos_type` names - 0 for the drive's own. A handler refuses a
format while the drive's volume is in use, and everything it can refuse -
a name its format cannot hold, a format the area is too small for - it
refuses before it writes. `FormatTags(drive, name, dos_type, tags)` is
the same with a tag list (`dos.dostags`); its `FORMAT_BlockSize` asks
for the unit the volume gives out space in, in bytes, where the handler
otherwise picks one by the volume's size:

| File system | `FORMAT_BlockSize` |
|---|---|
| posfs | the block: a power of two from 1 to 64 KiB, a multiple of the device's sector, on the flash of the 4 KiB erase sector |
| FAT32 | the cluster: a power of two from a sector to 32 KiB, with at least 65525 of them on the volume |
| exFAT | the cluster: a power of two from a sector to 32 MiB |
| flash disk | not taken |

A size the volume cannot have is refused with `ERROR_INVALID_ARGUMENT`,
except on a FAT drive whose format goes by the card's size, which takes
exFAT when FAT32 cannot have that cluster. Large units suit a large
volume of large files: fewer runs to find, a smaller map of what is
free, and more room left over at the end of each file. On a FAT drive whose DosType is `MSH` it
writes a partition table too, with one partition from 4 MiB on (16 MiB
past 32 GiB, 32 MiB past 512 GiB, never more than a 64th of the card),
where cards keep their volume; the volume's clusters are laid on the
same boundary. On the flash disk a format erases one sector, the
superblock's: the new log starts at the turn after the last one on the
flash, so what the volume before left is not the new one's, and its
sectors are erased one by one as the log comes to them. `C:Format DRIVE=DEVICE/K/A,NAME/K/A,FAT32/S,EXFAT/S,POSFS/S,QUICK/S,BLOCKSIZE/K/N`
asks first, then inhibits, formats and lets the drive go, and waits
until it shows the new volume; FAT32 and EXFAT choose the format on a
FAT drive, POSFS refuses a drive not mounted for posfs, with how to
give it posfs, and BLOCKSIZE gives `FORMAT_BlockSize`. `s3> format <device> <name>` does the same from the ROM's
debug shell, for a disk with no `C:` on it yet.

**A card or stick can go at any moment** - pulled out, the power cut -
and fat-handler writes so that what is left is a volume with something
lost at worst, never something wrong. What a change takes goes down
before what names it: a file's bytes, then its clusters in the table
(and on exFAT the bitmap), then the entry; clusters put on the end of a
file are linked on after their own entries, and a directory's new
cluster is cleared before it is linked on. What a change gives back
goes the other way: the entry first, then its clusters. A cut leaves at
worst clusters taken that no entry names, which a check gives back, a
file at its size before the write, or a renamed object under both
names. The volume is marked dirty on the medium before the first change -
a FAT32 card's table entry 1 in every copy, an exFAT card's volume
flags - and clean again once no file that was written to is open, so a
checker (`fsck.fat`, `fsck.exfat`, chkdsk) knows to look; a volume that
was dirty when it was mounted stays dirty. A file closed,
`ACTION_FLUSH`, and the dirty and clean marks have the handler send the
device `CMD_UPDATE`, which usb/disk.device passes on to the stick
([USB guide](usb.md#sticks-and-card-readers)), and only when something
was written since the last one.

`C:AddBuffers DRIVE/A,BUFFERS/N` sends `ACTION_MORE_CACHE`: BUFFERS is
added to the blocks a file system keeps in memory - a negative number
takes some away - and the answer is how many it keeps now; without
BUFFERS it only asks. fat-handler's cache holds a card's table and
directory blocks, never a file's bytes. It starts at the mountlist's
`Buffers` (32 when there is none), never goes below 4, and the count is
the handler's rather than the card's: the card in the slot has its cache
changed at once, and the next one starts at the same size. posfs on a
card or a stick keeps a cache of its blocks the same way, a megabyte's
worth to start, 32 blocks at the least. The file systems on the flash
and `RAM:` keep no buffers - the first read the flash through its
mapping, the other is memory - and answer `ERROR_ACTION_NOT_KNOWN`,
which AddBuffers prints as `DH0: keeps no buffers`.

## Consoles

`CON:` is a console in a window, and **each Open of a `CON:` name is a
window of its own**, closed when its last handle is. The name describes
the window: `CON:left/top/width/height/title/options`, an empty or 0
number being as much as the screen has left. Among the options after
the title, `CLOSE` gives it a close gadget, which ends the input;
`AUTO` opens it at the first read or write; `WAIT` keeps it after the
last close until a key is pressed; `WINDOW address` hands it a window
the program opened (`src/rom/handler/con/window.zig` lists them all).
One handle, `Open("CON:20/20/400/150/Output/CLOSE/WAIT", MODE_NEWFILE)`,
reads and writes the window. `RAW:` is the same window, starting raw.
`AUX:` is a console on the machine's console port - the USB port on the
boards, UART0 in QEMU - which every Open of it shares. The same handler
runs a console on any device that reads and writes a stream: a node
whose startup is a FileSysStartupMsg naming the device and its unit, as
`C:net/ShellServer` adds one for each connection (`TELNET<n>:` on
telnet.device, `SSH<n>:` on ssh.device), and as `DEVS:MountList` has
for the serial lines: `AUX1:` on the second UART, `AUX2:` on a USB FTDI
adapter, `AUX3:` on a USB CDC-ACM one (`Mount AUX2:`, then `Run NewShell
AUX2:`). Such a device's
`IOERR_ENDOFSTREAM` - the peer gone, or its input ended - ends the
console's input as Ctrl-\ does, raw or cooked.

Each console writes the system's banner before the first thing written
to it, so it stands above a shell's first prompt. A console set raw
before anything was written gets none: it is a program's channel - one
command run over SSH - not a terminal somebody reads. Nor does a console
only ever opened for writing, such as the window a program started from
the desktop prints into.

A console starts cooked: it edits a line, with a history and copy and
paste, and a read answers once Return is pressed. The line is UTF-8:
the cursor, Backspace and Delete go a character at a time, a mark of no
width going with the letter it is written on, and the history search
and the completion match in any case past ASCII too. Tab completes the
file or directory name before the cursor, looked up from the reading
program's current directory; when several names fit, it goes as far as
they agree, and a second Tab lists them - as wide as the window, or as
the terminal at the line's other end when the device knows its size
(serial.device's `SDCMD_TERMSIZE`, which ssh.device answers with the
client's window), or 80 columns. `SetMode(fh, 1)` makes
it raw - each byte as typed, without echo or editing - and
`SetMode(fh, 0)` cooked again. `WaitForChar(fh, microseconds)` tells
whether input comes within that time (a whole line, when cooked)
without reading it. Ctrl-C to Ctrl-F raise their signals in either mode,
and when raw the byte comes as well; Ctrl-\ is the end of the input.

The keys of a cooked line:

| Key | What it does |
|---|---|
| cursor left, right | a character left or right |
| Shift with cursor left or right, Home or End, Ctrl-A or Ctrl-Z | the start or the end of the line |
| cursor up, down | the line before or after in the history |
| Shift with cursor up, Ctrl-R | the newest line of the history that starts as the text before the cursor does |
| Shift with cursor down, Ctrl-B | an empty line, below the newest of the history |
| Backspace, Delete | the character before the cursor or under it deleted |
| Ctrl-W, Ctrl-U | the word before the cursor or all before it deleted |
| Ctrl-K, Ctrl-Y | what follows the cursor cut, and put back in at the cursor |
| Ctrl-X | the whole line deleted |
| Tab | the name before the cursor completed |
| Ctrl-S, Ctrl-Q | output held until the next key |

A console window keeps the rows that scroll off its top, and shows
them again: the wheel moves the window over them three rows a notch,
Shift with Page Up and Page Down a windowful, and a window with a size
gadget has a bar for it in its right border. Text further up is
selected and copied as any other. What is typed goes where the output
is, so a key brings the window back there; output that comes meanwhile
leaves the window on the rows it shows. The rows are kept as their
text, colours and all, in 64 KiB on the ESP32s and 512 KiB on the
64-bit machines - some 1,400 and 11,000 rows of forty characters - the
oldest given up for the newest; `ESC [ 3 J` clears them with the
screen. A program's other screen keeps none, nor do the rows of a
scroll region. A program that opens console.device itself asks for
all this with `CONFLAG_HISTORY`.

A console window speaks VT100 and the parts of xterm programs use:
the cursor, 256 colours, scroll regions, the other screen, the mouse.
Its text is UTF-8 both ways, what is written and what is typed, and its
controls are 7-bit: a byte past 0x7F is always part of a character, and
`ESC [` is the one CSI. A character takes the cells Unicode gives it
(unicode.library's `CharWidth`): none for a mark written on the one before,
two for a wide one - a CJK character, an emoji - which never starts in
a row's last column. A character the console's font lacks is drawn from
the font's [fallback fonts](fonts.md#fallback-fonts), in the middle of
its cell where that font's letters are of another width.

A character of no width - an accent, a vowel sign above or below its
letter, a virama, a joiner - is kept in the cell of the character
before the cursor, when the two are one cluster
(unicode.library's `ClusterEnd`). A cell keeps two of them and drops a
third; one with nothing to go with, at a row's start or behind an empty
cell, is dropped, and so is a format character such as U+200B. The
marks are drawn with their character, where the font's shaping sets
them, and they are the cell's: they move, scroll and go with it, and a
selection copies the character with its marks, the bytes that were
written. The cells stay the characters' own: `मुँह` is two cells, `म`
with its two signs and `ह`; a vowel sign that has a width stands in the
cell behind its consonant, `कि` as `क` and `ि`, and no conjunct is
formed across cells, `क्ष` being `क्` and `ष`.

Asked `CSI 18 t`, it answers its size as
`CSI 8 ; rows ; columns t` in its input, and `CSI 6 n` with the cursor's
place; on a console over a device the terminal at the other end
answers, if it can. A program that wants the size reads the answer in
raw mode, with WaitForChar giving up after a moment - which is how
`C:net/SSH` sizes its terminal. A window's answer reaches a waiting raw
Read in one piece, as a snip pasted into it does (con-handler 1.8); from
a device the bytes come as they arrive, and a reader there puts the
answer together.

```zig
const in = dl.Input() orelse return dos.RETURN_FAIL;
if (!dl.IsInteractive(in) or !dl.SetMode(in, 1)) return dos.RETURN_FAIL;
defer _ = dl.SetMode(in, 0);
while (dl.CheckSignal(exec.SIGBREAKF_CTRL_C) == 0) {
    if (!dl.WaitForChar(in, 100_000)) continue; // a tenth of a second
    const key = dl.FGetC(in);
    if (key < 0 or key == 'q') break;
    _ = Printf(dl, "key %x\n", .{key});
}
```

**A password** is typed without its echo: `ReadPassword(fh, buffer,
size)` puts the console raw, reads what is typed - Backspace and Delete
take back, Return ends - puts the console back in the mode it was in,
and writes a newline, so what comes next starts a line of its own. It
answers the characters' number, a NUL after them when there is room, or
-1 when Ctrl-C, Ctrl-\ or the input's end gave it up, with the buffer
wiped and `IoErr()` `ERROR_BREAK` for Ctrl-C. The prompt before it is
the program's. `C:net/Git` asks for a token this way, `C:net/SSH` and
`C:net/SCP` for a password, and `C:net/ShellServer` at a Telnet
session's start.

```zig
_ = dl.PutStr("Password: ");
_ = dl.Flush(dl.Output());
var password: [128]u8 = undefined;
const length = dl.ReadPassword(dl.Input(), &password, password.len);
if (length < 0) return dos.RETURN_WARN;
```
