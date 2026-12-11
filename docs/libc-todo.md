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
- dos.library 1.30: `DropArgStr`, which takes the argument line out of
  a command's `Input()`; `libc_arguments` calls it.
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
- Not there, and not declared: `freopen`, `tmpfile`, `tmpnam`, `setbuf`,
  `fgetpos`, `fsetpos`, `system`, the multibyte calls.
- The `.fd` holds the calls in the order they were written, the
  character classes behind the streams. They are sorted by area when 1.3
  is done (decided 11.12.2026), not before: sorting renumbers every LVO,
  and until then each stage adds its calls at the end.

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
| 1.4 | pthreads and C11's threads on exec's tasks, an `errno` for each task | libc-test's thread tests |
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
