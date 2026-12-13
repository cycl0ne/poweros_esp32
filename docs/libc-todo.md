# libc.library: the plan

A C library for PowerOS, so that C projects build for it: the calls of
ISO C, and after them POSIX's files, sockets and threads, each resting on
what the system has. This file holds the plan as it stood on 11.12.2026,
on the branch `libc.library`.

**For the 64-bit machines alone, to begin with**: RISC-V 64 (`rv64sbi`),
AArch64 (`a64psci`, `a64v80`) and x86-64 (`x64uefi`). One data model
(LP64) for all three, and no `setjmp` on Xtensa's windowed registers. The
ESP32s follow when the rest stands.

## Where it stands

**1.0 is written** (11.12.2026):

- `LIBS:libc.library`, 88 calls (`sdk/fd/libc_lib.fd`): a base for each
  opener, the heap, `string.h`, `ctype.h`, `stdlib.h`'s numbers, sorting,
  `rand` and `getenv`, `stdio.h`'s streams and the whole of `printf`,
  `atexit`'s list, and the argument line made into `argv`.
- `sdk/include`: `assert.h`, `ctype.h`, `errno.h`, `inttypes.h`,
  `setjmp.h`, `stdio.h`, `stdlib.h`, `string.h`.
- `sdk/libc`: only what no library can hold for a program (decided
  11.12.2026: no call of the C library is linked into a program) -
  - `start.zig`, `start.c`: the entry, and `exit`, `_Exit`, `abort` and
    `assert`'s failure, which leave the program by `longjmp`;
  - `stubs.zig`: the C names, each a jump through the library's table,
    made from the `.fd` at compile time, and the second names C has for
    one call (`strtoll` for `strtol`);
  - `setjmp.zig`: `setjmp` and `longjmp` for three architectures;
  - `variadic.c`: the `printf` family, which takes the arguments off
    `...` and hands the library a function that fetches them.
- dos.library 1.31: `DropArgStr`, which takes the argument line out of
  a command's `Input()`; `libc_arguments` calls it. Written as 1.30,
  which main's task stacks had taken by the merge.
- `addCProgram`, and C sources in `addProgram`.
- Host tests (`./zig build test-libc`), and six C programs in `C:test`
  (`chello`, `cstart`, `cstring`, `cstdlib`, `cstdio`, `cprintf`), which
  pass on RISC-V 64, AArch64 and x86-64 in QEMU.
- The autodocs and a guide (`sdk/docs/guides/c.md`).

What 1.0 left open:

- The C tests are run by hand in QEMU: no step of the build runs them.
- `a64v80` was not run; it is built from the same code as `a64psci`.
- No process without any handle was tried, only one with `>NIL:`.
- On x86-64 C is built with hidden visibility, because `elf2seg` takes
  no GOT relocation: it could take the ones the linker has relaxed.
- Since done with 1.1: `freopen`, `tmpfile`, `tmpnam`, `setbuf`,
  `fgetpos`, `fsetpos`, `system`, the multibyte calls.

**1.1, 1.2 and 1.3 are written** (11.12.2026): 452 calls, the library
was 1.3; with `getrusage` (12.12.2026) it is 1.4, 453 calls. Threads,
the plan's next stage, are 1.5.

- **1.1**: `math.h` whole, in three precisions (158 calls; errors
  through `errno`, no `fenv.h`); `time.h` and `sys/time.h` with the zone
  from `TZ` or `ENV:Sys/timezone`; `locale.h` ("C"); `signal.h` (Ctrl-C
  is `SIGINT`, looked for before a stream reads or writes and in
  `nanosleep`; the start hands the library its way out,
  `libc_way_out`); the `scanf` family; `wchar.h`, `wctype.h` and the
  multibyte calls, UTF-8 always, classes through unicode.library;
  what 1.0 left out of `stdio.h`, `stdlib.h`, `string.h`, and
  `strings.h`; `poweros-cc` (`sdk/tools/cc`, `zig build cc` in the SDK).
- **1.2**: a table of descriptors for each opener (`posix/_fd.zig`
  says how streams and descriptors share a handle); `unistd.h`,
  `fcntl.h` with record locks on dos's `LockRecord`, `sys/stat.h`,
  `dirent.h`, `utime.h`, `pwd.h`; POSIX's paths, switched on by
  `int __posix_paths = 1;` (`posix/_path.zig`, which every call that
  takes a name goes through).
- **1.3**: sockets as descriptors on bsdsocket.library, opened at an
  opener's first socket call; `netdb.h`, `arpa/inet.h`, `select`,
  `poll`, `ioctl`.
- The `.fd` is sorted by area since 1.3, and `sdk.libc.REVISION` is the
  revision a program's stubs are made for: the start refuses an older
  library.
- Tests: 135 host tests; C programs `cmath`, `ctime`, `csignal`,
  `cscanf`, `cwchar`, `cextra`, `cparts`, `cposix`, `cpaths`, `chttp`
  beside 1.0's. The plain `virt` and `virt64` steps have no network
  card: `chttp` reaches the host (10.0.2.2) on `virt-display
  -Dvirt-ui=none`, `virt64-display -Dvirt-ui=none` and `q35`.

**The acceptance of 1.1 and 1.2** (12.12.2026), against the whole
library, on RISC-V 64, AArch64 and x86-64 in QEMU:

- **Lua 5.4.7 builds unchanged** (`scripts/fetch-lua.sh`,
  `scripts/build-lua.sh <rv64|a64|a64v80|x64> [disk]`):
  `make -C src generic CC=poweros-<chip>-cc AR="poweros-ar rcu"
  RANLIB=poweros-ranlib MYLDFLAGS=-Wl,-z,stack-size=1048576`, without a
  warning. `generic`, since `posix` wants `sys/wait.h`, `popen`,
  `sigaction` and `_setjmp`. On the machine: `Set LUA_PATH ?.lua` (dos
  has no `./`) and `Set PATH C:`. Its own suite, `all.lua`: in portable
  mode (`_U=true`) 26 files pass, `files.lua:672` fails - it reads a
  file another stream has open for "w", which `fopen` "w" refuses with
  `EBUSY`; in full mode the same 26 pass (`big.lua` for `attrib.lua`),
  and `main.lua:67` (wants an sh shell for `os.execute`) and
  `attrib.lua:142` (wants a `./` component) fail as well.
- **SQLite 3.49.1's amalgamation with `shell.c` builds unchanged**
  (`scripts/fetch-sqlite.sh`, `scripts/build-sqlite.sh`) with
  `-DSQLITE_THREADSAFE=0 -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_OMIT_WAL`
  and for the shell `-DSQLITE_OMIT_POPEN`, and a C file of two lines
  linked in: `__posix_paths = 1` and a stack of 1 MiB. It works as a
  database: 418 statements give the database the host's build makes,
  byte for byte; a crash under a transaction is rolled back at the next
  boot; two shells on one file lock each other out as they should.
- What the two found in the library, fixed: the heap was quadratic
  (one pool allocation for every block; now segregated free lists in
  regions), `mktime` and `gmtime` refused years a `tm` holds, and
  `getrusage` (`sys/resource.h`) and `memory.h` were missing - the
  library is 1.4 for `getrusage`. `poweros-cc` takes
  `-Wl,-z,stack-size=N`.
- A review of 1.1 to 1.3 found six defects, each shown by a test
  (`tests/review.zig`, `creview`) and fixed: a handle used after it was
  closed when `freopen`, `dup`, `fdopen` or `closedir` met (four ways),
  `read` and `write` with a null buffer and no bytes trapped, and
  `sendto` with a null buffer sent the library's own memory.

What is open:

- **`fopen` "w" is exclusive** (dos's `MODE_NEWFILE`): a file being
  written cannot be read by another stream, unlike C elsewhere and
  unlike the library's own `open(O_CREAT|O_TRUNC)`. Lua's `files.lua`
  stops on it. To decide.
- A `struct` smaller than 8 bytes handed **by value** to a
  `callconv(.c)` function is lost on AArch64 in optimized builds: Zig
  0.16 lowers it to an `i64` and drops it (returns are right, RISC-V 64
  and x86-64 are right). No call of libc takes one - `inet_ntoa` is a
  wrapper in `variadic.c` that hands the library the number -, but any
  library of the tree that does is at risk on AArch64.
- Ctrl-C at a console prompt acts only after the next line: the
  library looks for it before a read, not while dos waits for one.
- `inet_pton`, `inet_ntop`, `inet_addr`, `inet_ntoa` go through
  bsdsocket.library and need it on the disk, though no network.
- Stream sockets are tested in QEMU alone (`chttp`): the host rig does
  not run the stack's task. Not tested at all: names resolved over DNS,
  IPv6 sockets, how long a timeout lasts.
- `sleep` and `usleep` wait on dos's tick and are not broken off by
  Ctrl-C as `nanosleep` is.
- Not there: `popen`, `sys/wait.h`, `sigaction`, `_setjmp`, `mmap`
  (SQLite's WAL), the wide `printf` and `scanf` families, `wcsftime`,
  `strptime`, `%m` and `%N$` in `scanf`, `fenv.h`, `tgmath.h`, a
  database of time zones, `environ`, a true `long double`, `clock` and
  `getrusage` as processor time.
- `poweros-a64v80-cc` is linked but was not run.

## The three parts

1. **`LIBS:libc.library`**, written in Zig, with its jump table from
   `sdk/fd/libc_lib.fd` as every library has it. The code is here: stdio,
   stdlib, formatting, mathematics, time.
2. **`sdk/include/`**: the C headers (`stdio.h`, `stdlib.h`, `string.h`
   ...), MIT as the SDK is. `stdarg.h`, `stdint.h`, `stddef.h` and
   `limits.h` are the compiler's own.
3. **`sdk/libc/`**: what is linked into every C program, which is only
   what no library can hold for it. No call of the C library is linked
   into a program, however small (`isdigit`, `abs`): a call that comes
   with a later stage goes into the library and its `.fd`.
   - the start: `_program_entry` opens the library, has it make `argc`
     and `argv`, calls `main` and closes the library after it; `exit`,
     `_Exit` and `abort`, which jump back into it;
   - the stubs: `printf` and the other C names, each a jump through the
     table, made from the `.fd`;
   - `setjmp` and `longjmp` for each architecture, which need their
     caller's frame;
   - the `printf` family in C (`variadic.c`): what takes a `va_list`
     hands the library a function that fetches its arguments one by one.

**A state for each opener.** C keeps state in globals (`errno`, `stdout`,
the heap, `atexit`). Each `OpenLibrary` gets a context of its own - a
base of its own, as bsdsocket.library hands out - with its own exec pool
and its own table of files. Closing it closes every file left open and
gives the whole heap back, whatever the program left behind.

**C code inside a library** (`sqlite3.c` in sql.library, say): the
library opens libc.library in its init and has one context for all its
callers.

## What the calls rest on

| C | PowerOS |
|---|---|
| `malloc`, `free`, `realloc` | the context's exec pool (`CreatePool`, `AllocPooled`) |
| `memcpy`, `memset`, `memmove` | exec's `CopyMem` and `SetMem`, as `sdk/program.zig` has them already |
| `fopen`, `fread`, `fgets`, `fseek` ... | dos's `Open`, `FRead`, `FGets`, `Seek`, `SetVBuf`, `Flush`: dos buffers already |
| `stdin`, `stdout`, `stderr` | `Input()`, `Output()`, `ErrorOutput()` |
| `remove`, `rename`, `tmpfile` | `DeleteFile`, `Rename`, `T:` |
| the `printf` and `scanf` families, `strtod` | a formatter of its own; the numbers shared with json.library |
| `getenv`, `setenv`, `system` | dos's `GetVar`, `SetVar`, `SystemTagList` |
| `exit`, `atexit`, `abort` | a `longjmp` back into the start, then the return code |
| `time`, `localtime`, `clock` | utility's dates, dos's time zone, exec's `UptimeUs` |
| `math.h` | Zig's `std.math`, exported |
| `wchar.h`, multibyte | UTF-8 always; case through unicode.library |
| `SIGINT` | dos's `CheckSignal` (Ctrl-C), looked at when reading and writing |
| later: `open`, `read`, `stat`, `opendir` | a table of descriptors on dos's handles, `Examine`, `ExAll` |
| later: `fcntl`'s locks, `ftruncate`, `fsync` | `LockRecord`, `SetFileSize`, `Flush` |
| later: sockets, `getaddrinfo`, `select` | bsdsocket.library |
| later: pthreads | exec's tasks, `SignalSemaphore`, `Waitable` |

Not at all: `fork`, `exec`, `mmap` of files, signals that interrupt,
`dlopen`.

## Stages

| Version | What | Done when |
|---|---|---|
| 1.0 | the library with its contexts, the headers, the start, the stubs; `addProgram` takes C sources; `string.h`, `ctype.h`, `stdlib.h`, `stdio.h` (without `scanf`), `errno`, `assert`, `setjmp` on three architectures | `hello.c` in `C:test` runs on the three 64-bit machines in QEMU |
| 1.1 | `math.h`, `time.h`, `scanf`, `locale.h` ("C" alone), `signal.h`, `wchar.h`; `poweros-cc`, a compiler wrapper for Makefiles | Lua builds unchanged and passes its tests |
| 1.2 | POSIX's files: `unistd.h`, `fcntl.h`, `sys/stat.h`, `dirent.h`; paths translated | SQLite's amalgamation with `shell.c` builds unchanged |
| 1.3 | sockets on bsdsocket: `sys/socket.h`, `netdb.h`, `select` and `poll` | a small HTTP client in C |
| 1.5 | pthreads and C11's threads on exec's tasks, an `errno` for each task | libc-test's thread tests |
| later | the ESP32s: RV32 on the P4, Xtensa on the S3 with its windowed `setjmp` | `hello.c` on every chip |

With 1.2, way A of `docs/sql-todo.md` is small: `sqlite3.c` unchanged,
and sql.library a thin layer around it - on the 64-bit machines.

## Tests

- **Host tests** of each area through the jump table; the formatter and
  `strtod` against known vectors.
- **`scripts/fetch-libc-test.sh`**: musl's libc-test (MIT), pinned into
  `toolchain/`, built as C programs against this library and run in QEMU.
- **C programs in `C:test`**: the first C in the tree, as tests alone.

## Risks

- **The stack.** C projects count on megabytes. The start runs `main`
  through exec's `NewStackRun` on a larger stack; 256 KB proposed, to be
  set by a symbol.
- **Relocations.** Whether `elf2seg` reads all a C object holds shows at
  the first link: the Wi-Fi driver's GCC archives needed `tools/addends`.
- **`long double`.** 80 bits on x86-64, 128 on AArch64 and RISC-V 64:
  `printf("%Lf")` and `strtold` at the precision of a double to begin
  with.
- **`va_list`.** Three shapes on three architectures; a call that takes
  one (`vfprintf`) hands the library a pointer to it.
- **Size.** Some 15 to 20 thousand lines of Zig up to 1.2, and the
  headers (an estimate).

## Decided as proposed, until said otherwise

1. **Paths** are PowerOS's (`Work:dir/file`), handed through unchanged;
   POSIX's (`/tmp` to `T:`, `/dev/null` to `NIL:`, `..`) are translated
   from 1.2 on, switched on by a program for itself.
2. **Return codes**: `EXIT_FAILURE` is 20 (`RETURN_FAIL`); anything else
   goes through as it is.

Not in this plan: C headers for PowerOS's own interfaces (exec, dos and
intuition called from C). That is work of its own.
