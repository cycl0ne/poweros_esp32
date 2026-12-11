# Programs in C

A program written in C builds against the SDK as one in Zig does, and
runs on libc.library: the C library's calls on what the system has. This
is for the 64-bit machines alone - RISC-V 64, AArch64 and x86-64 - where
an `int` is 32 bits and a `long`, a `size_t` and a pointer are 64.

Every call of the library is in its [autodoc](../autodocs/libc.md). This
guide says how a C program is built, what it finds when `main` is
called, and where C here is not C elsewhere.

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
the set `dev`.

## What is there

| Header | What it has |
|---|---|
| `stdio.h` | streams on dos's files - `fopen` to `fclose`, reading, writing, `fseek`, `ftell`, `setvbuf`, `remove`, `rename` - and the `printf` family, every conversion of C99 |
| `stdlib.h` | `malloc`, `calloc`, `realloc`, `free`; `strtol`, `strtoul`, `strtod` and the calls on them; `qsort`, `bsearch`; `rand`; `getenv`; `exit`, `atexit`, `abort`, `_Exit` |
| `string.h` | the `mem` and `str` calls, `strtok_r`, `strdup`, `strerror` |
| `ctype.h` | the "C" locale's classes and cases: ASCII's |
| `setjmp.h` | `setjmp`, `longjmp` |
| `errno.h`, `assert.h`, `inttypes.h` | `errno` and its values, `assert`, the `PRI` macros |

`stdarg.h`, `stddef.h`, `stdint.h`, `stdbool.h`, `limits.h` and
`float.h` are the compiler's own. Not there yet: `math.h`, `time.h`,
`scanf`, `locale.h`, `signal.h`, `wchar.h`, and everything of POSIX -
`open`, `stat`, sockets, threads. A header declares only what exists, so
what is missing fails to compile, not to link.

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

## Where C here is not C elsewhere

- **Paths are dos's**: `Work:notes/today.txt`, a `/` in front for the
  parent, `T:` for temporary files. Nothing is translated: `fopen("/tmp/x",
  "w")` is not a file in a folder `tmp`.
- **A file cannot be sought past its end**: `fseek` there fails with
  `EINVAL`.
- **A file open for writing is open once**: a second `fopen` of a file
  opened with `"w"` fails with `EBUSY`.
- **`rename` does not replace**: onto a name that exists it fails with
  `EEXIST`.
- **A `long double`** is printed and read at the precision of a double.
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
