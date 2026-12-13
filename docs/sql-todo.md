# sql.library: the plan, not yet begun

A library in `LIBS:` that reads and writes SQLite databases and runs SQL on
them, on the 64-bit machines: RISC-V 64, AArch64 (both of its chips) and
x86-64. Nothing of it is written; this file holds the plan as it stood on
13.12.2026.

## Decided: SQLite's own code, on the 64-bit machines alone

SQLite's amalgamation (`sqlite3.c`, 3.49.1), fetched by
`scripts/fetch-sqlite.sh` - pinned by its sha256, into `toolchain/sqlite`,
never committed - and compiled into the library. libc.library's acceptance
of 1.2 showed the amalgamation builds unchanged for the three machines and
works as a database there: the same file as the host's build makes, byte
for byte, a crash under a transaction rolled back, two processes locking
each other out (`docs/libc-todo.md`).

Not taken: SQLite written anew in Zig, which every chip could have had, for
some 30 to 40 thousand lines (its outline is in this file's history). The
ESP32s have no sql.library; the library is in `rv64_only` and the set `dev`.

## How SQLite is fitted in

The amalgamation is made to be built into a system it does not know:
`SQLITE_OS_OTHER=1` leaves out its Unix and Windows layers, and the library
gives it, in Zig, what those would have:

- **Files: a VFS on dos.library** (`vfs/`). `Open` (MODE_OLDFILE, or
  MODE_READWRITE to create; exclusive creation by looking first), `Read`
  and `Write` at a 64-bit offset (`Seek`), `SetFileSize`, `Flush` for
  `xSync`, `ExamineFH` for the size, `DeleteFile`, `Lock` for `xAccess`,
  and dos's own names for `xFullPathname` - no POSIX paths, so no
  `__posix_paths`. SQLite's locks through `LockRecord` on its own lock
  bytes, the bytes its Unix layer locks, so that the rules are the same.
  `xSleep` by timer.device, `xCurrentTime` from dos's clock,
  `xRandomness` from the clock and the task. Temporary files in `T:`;
  `:memory:` needs no file.
- **Memory: exec's**, by `SQLITE_CONFIG_MALLOC`: `AllocVec` with the size
  in front of the block, for `xSize`. What a program may use is the
  caller's to bound (`sqlite3_soft_heap_limit64`).
- **Between tasks: exec's semaphores**, by `SQLITE_MUTEX_APPDEF`. A
  `SignalSemaphore` may be taken again by the task that has it, which is
  SQLite's recursive mutex; its fast one is the same. `SQLITE_THREADSAFE=1`:
  any task may use any connection, one call at a time.
- **A stack of its own.** A call of the library runs on its caller's
  task, whose stack may be 32 KiB, and SQLite recurses: an expression
  nested 900 deep wanted 1 MiB in libc's acceptance. Every call that goes
  into SQLite runs on a stack of the connection's own by exec's
  `StackRun` (256 KiB proposed), and `SQLITE_MAX_EXPR_DEPTH` comes down to
  what that stack holds.
- **The C library: libc.library, for what is left.** With the above
  SQLite still calls `memcpy`, `memcmp`, `strlen`, `strcmp` and the like,
  and a few of `math.h`'s. They go to libc.library through its stubs, as
  a C program's calls do: the library opens libc.library in its init and
  hands the base to the stubs (`@import("crt").stubs.use(base)`). The SDK
  offers that to a library of Zig's that carries C (`c_sources`); this is
  the first to use it. One base serves all the library's tasks, which is
  right only for calls that keep nothing of an opener's: no `FILE`, no
  `malloc`, no `errno` read. Which calls SQLite reaches is the first thing
  stage 1.0 finds out, and a check of the build keeps the list.
- **Options**: `SQLITE_OS_OTHER=1`, `SQLITE_THREADSAFE=1`,
  `SQLITE_MUTEX_APPDEF=1`, `SQLITE_OMIT_LOAD_EXTENSION`,
  `SQLITE_MAX_MMAP_SIZE=0`, and `SQLITE_OMIT_WAL` until stage 1.2.
- **Without the sources** the build leaves the library out with a line
  that says so, as it does the fonts it has not got, and its tests are
  skipped.

## The API (`sdk/fd/sql_lib.fd`, `sdk.sql`)

After SQLite's C API, named as json.library names its calls:

- **Database:** `OpenSQLDatabase(name, flags)`, `CloseSQLDatabase`,
  `SQLError` (code and text), `LastSQLRowID`, `CountSQLChanges`
- **Statements:** `PrepareSQL`, `StepSQL` (a row, done, or an error),
  `ResetSQL`, `DisposeSQLStatement`
- **Parameters:** `BindSQLInteger`, `BindSQLNumber`, `BindSQLText`,
  `BindSQLBlob`, `BindSQLNull`, `FindSQLParameter`
- **Columns:** `CountSQLColumns`, `GetSQLColumnName`, `GetSQLColumnType`,
  `GetSQLInteger`, `GetSQLNumber`, `GetSQLText`, `GetSQLBlob`
- **In one call:** `ExecuteSQL(db, text, hook)`, a `utility.Hook` called
  for each row
- **Later:** a time to wait for a busy database, functions and collations
  of the caller's through hooks, backup and blob calls, and a `sqlite3.h`
  for C programs whose calls are the library's, so that ported C code
  uses sql.library and carries no copy of SQLite.

## The parts (`src/disk/libs/sql/`)

- `sql.zig`, `sql_init.zig`: the library; libc.library opened, the stubs
  given its base, SQLite configured (`sqlite3_config`) and started
  (`sqlite3_initialize`) once.
- One file per call, with its contract, as every library has them.
- `vfs/`: the files, the locks, the clock, the randomness.
- `_memory.zig`, `_mutex.zig`, `_stack.zig`: exec's blocks, semaphores
  and stacks for SQLite.
- `toolchain/sqlite/sqlite3.c` through `c_sources`, with the options
  above.
- `C:SQL` (Zig, on the API): `SQL <database> [<statement>]`, a prompt
  without one; rows as a list, in columns or as CSV.

## Stages

| Version | What | Checked by |
|---|---|---|
| 1.0 | The library with SQLite in it: the VFS, memory, semaphores, stacks; the database, statement, parameter and column calls, `ExecuteSQL`; `C:SQL` | libc's acceptance again through the library: 418 statements giving the host's database byte for byte, two tasks on one file, a crash under a transaction rolled back |
| 1.1 | A busy database waited for, the caller's functions and collations, backup and blob calls, `sqlite3.h` | sqllogictest |
| 1.2 | WAL: the VFS's shared memory on memory the tasks share - one address space, so no `mmap` | files taken both ways, two processes in WAL mode |
| later | FTS5, R-Tree, the math functions, as options | their tests from SQLite's sources |

## Tests and what goes with it

- **Host tests** of every call through the jump table, with `sqlite3.c`
  built for the host; skipped where it was not fetched, as css's and
  html's are.
- **`scripts/fetch-sqllogictest.sh`**: SQLite's own corpus of tests, in
  the public domain, pinned by its sha256 into `toolchain/`.
- **`scripts/sql-compare.sh`**: files taken both ways against the host's
  `sqlite3`.
- **`C:test/SQL`** in QEMU on posfs, FAT and `RAM:`, two processes on one
  file among it, on the three machines.
- **Documentation**: the autodocs, a guide `sdk/docs/guides/sql.md`,
  `modules.md`, the README.

## To find out in stage 1.0

- Which of libc.library's calls SQLite reaches with `SQLITE_OS_OTHER`,
  and that none of them keeps an opener's state.
- The stack a connection needs, and the `SQLITE_MAX_EXPR_DEPTH` it holds.
- Whether `Flush` on FAT and on SMB writes through to the medium; posfs
  does, by `ACTION_FLUSH`.
- Whether posfs keeps record locks; FAT, the flash file system, SMB and
  `RAM:` do. Where a handler has none, a database is opened for the
  opener alone.
- The library's size on the disk (the shell linked with SQLite was about
  1.2 MB).
- The AArch64 chip of ARMv8.0 (`a64v80`, the CM4 and the Pi 4B), which
  no QEMU step runs: on hardware.
