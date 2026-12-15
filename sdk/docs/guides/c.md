# Programs in C

A program written in C builds against the SDK as one in Zig does, and
runs on libc.library: the C library's calls, and POSIX's files and
sockets, on what the system has. This
is for the 64-bit machines alone - RISC-V 64, AArch64 and x86-64 - where
an `int` is 32 bits and a `long`, a `size_t` and a pointer are 64.

Every call of the library is in its [autodoc](../autodocs/libc.md). This
guide says how a C program is built - by the SDK's build or by a
Makefile -, what it finds when `main` is called, what there is of files,
sockets, time and signals, and where C here is not C elsewhere.

## Building one

```c
/* hello.c */
#include <stdio.h>

int main(int argc, char **argv)
{
    printf("hello, %s\n", argc > 1 ? argv[1] : "world");
    return 0;
}
```

```zig
// build.zig
const std = @import("std");
const poweros_sdk = @import("poweros_sdk");

pub fn build(b: *std.Build) void {
    const sdk = b.dependency("poweros_sdk", .{});
    const seg = poweros_sdk.addCProgram(b, sdk, .{
        .name = "hello",
        .sources = &.{b.path("hello.c")},
        .chip = .rv64sbi,
    });
    b.getInstallStep().dependOn(&b.addInstallBinFile(seg, "hello.seg").step);
}
```

`addCProgram` compiles the sources against the SDK's headers
(`sdk/include`), links them with the SDK's start and makes the load
file. Every call of the C library is libc.library's; what is linked
into the program is its entry and its way out (`exit`, `abort`), the C
names of the library's calls - a jump through its table each -,
`setjmp` and `longjmp`, and the few lines of each `printf` that take
its arguments off the `...`. `.flags` are handed to the compiler as they are (`-DNAME`,
`-std=c99`), `.includes` are folders of the program's own headers. It
refuses a chip that is not one of the 64-bit ones (`hasC`).

`LIBS:libc.library` has to be on the disk the program runs from: it is in
the set `dev`. A program runs on the library it was built for or a later
one: its stubs jump through that revision's table, and the start
refuses an older library with a line in the system log.

## Building with a Makefile

A C project that comes with a Makefile is built with `poweros-cc`, a
compiler by the usual command line:

```sh
cd sdk && ../zig build cc            # installs into sdk/zig-out
PATH=$PWD/zig-out/bin:$PATH
make CC=poweros-rv64-cc AR=poweros-ar RANLIB=poweros-ranlib
```

`zig build cc` puts the wrapper, `elf2seg`, the headers and for each
chip the start, the stubs and the linker script under one prefix
(`-p <prefix>` names another). The chip is in the name it is called by
- `poweros-rv64-cc`, `poweros-a64-cc`, `poweros-a64v80-cc`,
`poweros-x64-cc` - or in `POWEROS_CHIP` for plain `poweros-cc`.

It takes what a Makefile hands a compiler: `-c`, `-o`, `-I`, `-D`,
`-O2`, objects and `.a` archives. `-o name` on a link line is the load
file itself, ready for the disk; `POWEROS_KEEP_ELF=1` keeps the ELF
beside it. Everything is in the one library, so `-lc`, `-lm`, `-ldl`,
`-lpthread` and their kin are taken and dropped, as are `-Wl,...`,
`-s`, `-static`, `-fPIC` and `-flto`; `-shared` is refused. The example
is `src/disk/c/test/cparts/Makefile`.

A program that needs more stack than 256 KiB names it on the link line,
`-Wl,-z,stack-size=1048576`, and the wrapper links the `__stack_size`
for it: the project's sources stay as they are. A stack run past its end
halts the machine, so a program that recurses deeply - an interpreter,
a parser - is given one.

Two real projects are built this way, unchanged, by scripts that fetch
them into `toolchain/` and build them for a chip:

- **Lua 5.4.7** (`scripts/build-lua.sh <rv64|a64|a64v80|x64> [disk]`):
  `make -C src generic CC=poweros-<chip>-cc AR="poweros-ar rcu"
  RANLIB=poweros-ranlib MYLDFLAGS=-Wl,-z,stack-size=1048576`. On the
  machine `Set LUA_PATH ?.lua`, since dos has no `./`; a chunk on
  `stdin` is `lua - <file`.
- **SQLite 3.49.1** with its shell (`scripts/build-sqlite.sh <chip>`):
  `-DSQLITE_THREADSAFE=0 -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_OMIT_WAL`,
  `-DSQLITE_OMIT_POPEN` for the shell, and a small C file with
  `__posix_paths` and a 1 MiB stack - SQLite makes a name absolute by
  putting `getcwd` and a slash in front of it.

## What is there

| Header | What it has |
|---|---|
| `stdio.h` | streams on dos's files - `fopen`, `freopen`, `fdopen` to `fclose`, reading, writing, `fseek`, `ftell`, `fgetpos`, `setvbuf`, `remove`, `rename`, `tmpfile`, `tmpnam`, `fileno` - and the `printf` and `scanf` families, every conversion of C99 |
| `stdlib.h` | `malloc`, `calloc`, `realloc`, `free`, `aligned_alloc`; `strtol`, `strtoul`, `strtod` and the calls on them; `qsort`, `bsearch`; `rand`; `getenv`, `setenv`, `unsetenv`, `putenv`; `system`; the multibyte calls; `mkstemp`, `realpath`; `exit`, `atexit`, `quick_exit`, `abort`, `_Exit` |
| `string.h`, `strings.h` | the `mem` and `str` calls, `strtok_r`, `strdup`, `strndup`, `strerror`, `strlcpy`, `memmem`, `strcasecmp` and BSD's old names |
| `ctype.h` | the "C" locale's classes and cases: ASCII's |
| `math.h` | all of C99's, each for `double`, `float` and `long double` |
| `time.h`, `sys/time.h` | `time`, `clock`, `mktime`, `gmtime`, `localtime` and their `_r` forms, `strftime`, `tzset`, `clock_gettime`, `nanosleep`, `gettimeofday`, `utimes` |
| `locale.h` | `setlocale` and `localeconv` for the one locale there is, "C" |
| `signal.h` | `signal` and `raise`, C's six signals |
| `wchar.h`, `wctype.h` | wide strings and numbers, UTF-8 to and from wide characters, wide characters on streams, classes and case |
| `setjmp.h` | `setjmp`, `longjmp` |
| `sys/resource.h`, `memory.h` | `getrusage` - the time gone by as user time, the rest 0 -; `memory.h` is `string.h` by its old name |
| `errno.h`, `assert.h`, `inttypes.h`, `limits.h` | `errno` and its values, `assert`, the `PRI` and `SCN` macros, the compiler's limits and POSIX's (`PATH_MAX`) |
| `unistd.h`, `fcntl.h` | descriptors: `open`, `read`, `write`, `close`, `lseek`, `dup`, `dup2`, `fcntl` with record locks, `access`, `unlink`, `chdir`, `getcwd`, `ftruncate`, `fsync`, `isatty`, `sleep` |
| `sys/stat.h`, `dirent.h`, `utime.h`, `pwd.h`, `sys/types.h` | `stat`, `fstat`, `mkdir`, `chmod`; `opendir`, `readdir`; `utime`; the one user there is |
| `sys/socket.h`, `netinet/in.h`, `netinet/tcp.h`, `arpa/inet.h`, `netdb.h` | sockets on bsdsocket.library, addresses as text, `getaddrinfo` |
| `sys/select.h`, `poll.h`, `sys/ioctl.h` | `select` and `poll` over sockets, files and consoles; `ioctl` for a socket |
| `sqlite3.h` | SQLite's C API, on sqlite.library 1.1: opened at the program's first call of it ([guide](sqlite.md#c-programs)) |

`stdarg.h`, `stddef.h`, `stdint.h`, `stdbool.h` and `float.h` are the
compiler's own. Not there: `fenv.h`, `tgmath.h`, `complex.h`, the wide
`printf` and `scanf` families, `strptime`, `sigaction`, `sys/wait.h`,
threads, `mmap`, `fork`, `exec`, `popen`, `dlopen`. A header declares only what
exists, so what is missing fails to compile, not to link.

## What a program finds

- **`argv`** is the argument line cut at spaces, the program's name
  first. Double quotes keep spaces, and in them `*"` is a quote and `**`
  an asterisk, as dos has it.
- **`stdin`, `stdout`, `stderr`** are the process's `Input()`,
  `Output()` and `ErrorOutput()`. The argument line, which dos hands a
  command through its input too, is taken out of it before `main`
  (dos's `DropArgStr`): what `stdin` gives is input. `stderr` is the output where a process
  has no error output, and holds nothing back. A program without a
  console has all three; a call on them fails as any call can.
- **The stack** `main` runs on is 256 KiB, whatever the shell gave the
  command. A program that needs another size says so:

  ```c
  unsigned long __stack_size = 1024 * 1024;
  ```

- **The return code** goes to the shell as it is. `EXIT_FAILURE` is 20,
  dos's `RETURN_FAIL`; 5 is a warning and 10 an error to a script.
- **When it ends** - by `return`, `exit` or `abort` - every stream is
  written out, the files it left open are closed and all its memory is
  given back, whether it freed it or not.

## Files by descriptor

Every program has a table of descriptors beside its streams. 0, 1 and 2
are the process's input, output and error output, the handles `stdin`,
`stdout` and `stderr` are streams on. A descriptor reads and writes
without a buffer and a stream with dos's, on one handle, and dos keeps
the two in step: `write(1, ...)` after a `printf` comes out after it.
What only a stream knows - a byte `ungetc` pushed back, its end mark -
a descriptor does not see.

- **A standard stream follows its number.** `dup2(file, 1)` makes
  `stdout` write that file, `close(1)` leaves it without one, and
  `freopen` on `stdout` takes number 1 along to the new file.
- **`fileno` and `fdopen`** go between the two: a descriptor `fileno`
  made of a stream of `fopen`'s is closed with the stream, and `fclose`
  of a stream `fdopen` made closes its descriptor.
- **`stat`** makes the mode from dos's protection bits, has one date
  for its three times, and makes `st_ino` and `st_dev` of the name:
  there are no inode numbers. `lstat` is `stat`.
- **Record locks** (`fcntl` with `F_SETLK`) are dos's `LockRecord` with
  POSIX's ranges; all the locks a program holds on a file go when it
  closes a descriptor it locked through.
- **`unlink` of a file the program has open** deletes it at its last
  close: dos does not delete an open file.
- **A place past the end** is where `lseek` may stand; the file grows
  at the next write, zeros between.
- **One user**: uid 0, named by `$USER` (else "root"), at home in
  `$HOME` (else `SYS:`).

## POSIX's paths

A path is dos's unless the program asks for POSIX's:

```c
int __posix_paths = 1;      /* read by the start, before main */
```

Then `/` is `SYS:`, `/tmp` is `T:`, `/dev/null` is `NIL:`, `/dev/tty`
is the console, `/Work/dir/file` is `Work:dir/file`, and `.`, `..` and
doubled slashes mean what POSIX says. A name with a colon in it is
still dos's own. `getcwd` and `realpath` answer in the same form.
Every call that takes a file's name goes by it, `fopen` and `freopen`
too. A program ported from elsewhere that builds names itself -
`getcwd`, a slash, a file - needs it.

## Sockets

A socket is a descriptor of the same table: `read`, `write`, `close`,
`dup`, `fcntl(O_NONBLOCK)` and `fstat` work on it. bsdsocket.library is
opened by a program's first socket call; without it the calls fail with
`ENETDOWN`, and a program that makes none runs on a machine with no
network. The layouts are bsdsocket's, BSD's: a `sockaddr` begins with
`sa_len`, then `sa_family`, a byte each.

`select` and `poll` take sockets, files and consoles together. A socket
is ready when the stack says so; a file and `NIL:` always; a console
may always be written and may be read once a line was typed, which is
looked for every 50 ms while sockets are waited for too. `POLLHUP` and
`POLLERR` are never answered: a connection that ended reads as ready,
and the read says what happened. There is no `SIGPIPE` (`EPIPE`
instead) and no `AF_UNIX`.

## Time

`time` counts seconds from 1970 in UTC, from the system's clock, which
keeps local time. The zone `localtime` uses is `TZ` when it holds a
POSIX rule (`CET-1CEST,M3.5.0,M10.5.0/3`), else the first line of
`ENV:Sys/timezone`, else the system's offset alone; it is read at the
first use and again only by `tzset`. There is no database of zones:
`TZ=Europe/Berlin` says nothing. `clock` counts the time gone by since
the program began, not the processor's time for it.

## Signals

Nothing interrupts a program. Ctrl-C is `SIGINT`, looked for when a
stream reads or writes, while a read waits at the console for a line,
and while `nanosleep` waits: a handler set by `signal` is called there,
and without one the program ends with "***Break" and the code 5, as
dos's commands do. A read the handler lets go on waits for its line
again, with what was typed of it. A program that computes without
reading, writing or sleeping does not see it. `raise`
calls the handler at once; the other signals' default ends the program
with a line on `stderr` and the code 20, the streams written out and
`atexit`'s functions not called. A bad pointer raises no signal: that
stays exec's.

## Where C here is not C elsewhere

- **Paths are dos's**: `Work:notes/today.txt`, a `/` in front for the
  parent, `T:` for temporary files - unless the program asks for
  POSIX's (above). `tmpfile` and `tmpnam` are in `T:`.
- **`"x"` looks and then makes the file**: two programs at the same
  instant may both succeed. A file opened with `"w"` is shared, as
  elsewhere (since 1.5): another stream can read it while it is written.
- **A seek past the end grows the file** at once on a stream that may
  write, zeros between; on one that only reads it fails with `EINVAL`.
- **`rename` does not replace**: onto a name that exists it fails with
  `EEXIST`.
- **A `long double`** is printed, read and computed with at the
  precision of a double.
- **Mathematics reports through `errno`** (`EDOM`, `ERANGE`), not
  through floating-point exceptions.
- **Text is UTF-8 and a `wchar_t` a code point**, in every locale -
  there is one. The width and precision of `%ls` count bytes, and a
  stream takes bytes and wide characters alike.
- **An asterisk in double quotes is dos's escape** on a command line:
  `lua -e "print(6 ** 7)"` is `6*7` to the program, as `argv` has it.
- **`setenv` sets a variable of the process's own**, gone when the
  program ends; what `system` starts sees it. The shell ends a bare
  `$name` at an underscore: a line for `system` writes `${MY_NAME}`.
- **`errno` is the program's**, one number: there are no threads yet.

## C inside a library of Zig's

`addProgram` takes C sources too (`.c_sources`), for a library or a
device in Zig that carries C code. Its root imports the module `crt`,
opens libc.library in its init and hands the base to the stubs:

```zig
const crt = @import("crt");

const lib = sys_base.OpenLibrary(sdk.libc.LIBCNAME, 1) orelse return null;
crt.stubs.use(@ptrCast(lib));
```

That is one base - one heap, one `errno`, one place of `strtok` - for
everything the library's C code does, for all of its callers. `exit`,
`_Exit` and `abort` are a program's and are not there: such a library
says itself what they mean in it.
