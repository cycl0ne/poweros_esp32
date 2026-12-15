# sqlite.library: the plan, stage 1.1 done

A library in `LIBS:` that reads and writes SQLite databases and runs SQL on
them, on the 64-bit machines: RISC-V 64, AArch64 (both of its chips) and
x86-64. Stage 1.0 is written (15.12.2026): the library, `C:SQL`,
`C:test/sqltest`, the host tests (`./zig build test-sqlite`), the autodoc
and the guide (`sdk/docs/guides/sqlite.md`). Stage 1.1 is written
(15.12.2026): the caller's functions and collations, copies and blobs,
SQLite's C API as calls of the library and `sqlite3.h` for C,
`C:test/csqlite`. What is below is the plan as it stood on 13.12.2026,
with what 1.0 and 1.1 found out at the end.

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
ESP32s have no sqlite.library; the library is in `rv64_only` and the set `dev`.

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

## The API (`sdk/fd/sqlite_lib.fd`, `sdk.sqlite`)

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
- **Waiting:** `SetSQLBusyTime(db, ms)`, brought forward into 1.0 - two
  tasks on one file need it from the start.
- **1.1:** functions and collations of the caller's through hooks
  (`CreateSQLFunction`, `CreateSQLCollation`, the `GetSQLValue...` and
  `SetSQLResult...` calls, `GetSQLAggregate`), `BackupSQLDatabase`, the
  blob calls (`OpenSQLBlob` to `CloseSQLBlob`); and every function of
  SQLite's C API the build has, a call under its own name, with
  `sqlite3.h` for C programs whose calls are the library's, so that
  ported C code uses sqlite.library and carries no copy of SQLite.

## The parts (`src/disk/libs/sqlite/`)

- `sqlite.zig`, `sqlite_init.zig`: the library; libc.library opened, the stubs
  given its base, SQLite configured (`sqlite3_config`) and started
  (`sqlite3_initialize`) once.
- One file per call, with its contract, as every library has them.
- `vfs/`: the files, the locks, the clock, the randomness.
- `_memory.zig`, `_mutex.zig`, `_database.zig`: exec's blocks,
  semaphores, and each database's stack and statements, for SQLite.
- `toolchain/sqlite/sqlite3.c` through `c_sources`, with the options
  above.
- `C:SQL` (Zig, on the API): `SQL <database> [<statement>]`, a prompt
  without one; rows as a list, in columns or as CSV.

## Stages

| Version | What | Checked by |
|---|---|---|
| 1.0 | The library with SQLite in it: the VFS, memory, semaphores, stacks; the database, statement, parameter and column calls, `ExecuteSQL`; `C:SQL` | libc's acceptance again through the library: 436 statements giving the host's database byte for byte, two tasks on one file, a crash under a transaction rolled back |
| 1.1 | The caller's functions and collations, backup and blob calls, `sqlite3.h` | sqllogictest |
| 1.2 | WAL: the VFS's shared memory on memory the tasks share - one address space, so no `mmap` | files taken both ways, two processes in WAL mode |
| later | FTS5, R-Tree, the math functions, as options | their tests from SQLite's sources |

## Tests and what goes with it

- **Host tests** of every call through the jump table, with `sqlite3.c`
  built for the host; skipped where it was not fetched, as css's and
  html's are.
- **`scripts/fetch-sqllogictest.sh`**: SQLite's own corpus of tests
  (GPL, BSD, MIT or CC0, as its user likes), cloned with fossil, its
  check-in and a sha256 of its files pinned, into `toolchain/`;
  **`scripts/sqllogictest.sh`** runs it (1.1).
- **`scripts/sql-compare.sh`**: files taken both ways against the host's
  `sqlite3`.
- **`C:test/sqltest`** in QEMU on posfs, FAT and `RAM:`, two processes on one
  file among it, on the three machines.
- **Documentation**: the autodocs, a guide `sdk/docs/guides/sqlite.md`,
  `modules.md`, the README.

## What stage 1.0 found out

- **libc.library's calls** SQLite reaches with the options above:
  `fabs`, `localtime`, `memchr`, `memcmp`, `strchr`, `strcmp`, `strcspn`,
  `strlen`, `strncmp`, `strrchr`, `strspn`; `memcpy`, `memmove` and
  `memset` are the SDK's, on exec. None keeps an opener's state but
  `localtime`'s buffer, which SQLite reads under its main mutex and copies
  out. The base is the library's own, opened in its init.
- **The stack**: an ordinary statement takes some 10 KB, an expression 990
  deep 415 KB, on each of the three machines (measured by a pattern on the
  stack, high-water mark at close); 1 MiB a database holds
  `SQLITE_MAX_EXPR_DEPTH`'s 1000 with room. An expression 1010 deep is
  refused ("Expression tree is too large"). A host test cannot measure
  it: the host's `StackRun` does not change stacks.
- **Record locks**: posfs keeps them as the others do; the locks, two
  processes on one file and a transaction cut off pass on posfs (`SYS:`,
  `Work:`) and `RAM:`, on the three machines.
- **The acceptance**: a script of 436 statements (tables of every kind of
  value, indexes, a view, triggers, updates, deletes, `ALTER TABLE`,
  transactions, `VACUUM`, `ANALYZE`, and queries over the result) run by
  `C:SQL` gives the host build's database and output byte for byte -
  sha256 the same on RISC-V 64, AArch64 and x86-64, on `RAM:` and
  `Work:`.
- **A file that may not be written** is opened to be read and says so
  (`SQLITE_READONLY` on a change), as SQLite's Unix layer does.
- **The size**: 950 to 960 KB on the three machines.
- **The shell's quoting**: `*` is AmigaDOS's escape character inside
  quotes too, so `SQL db "SELECT * FROM t;"` does not reach SQLite as
  written; `SELECT **` or a script file. Said in the guide.

## What stage 1.1 found out

- **The handles are SQLite's**: a `sqlite.Database` is the `sqlite3`, a
  `sqlite.Statement` the `sqlite3_stmt`, so the library's calls and those
  under SQLite's names take each other's. The library's block of a
  database - its stack and semaphore - hangs on the connection as client
  data (`"sqlite.library"`, refused to a caller with `SQLITE_MISUSE`), and
  its destructor gives the block back when SQLite lets the connection go:
  at `sqlite3_close_v2` with statements left, after the last
  `sqlite3_finalize`.
- **SQLite's C API**: 248 functions of the build are calls under their
  own names, from LVO -212 on, written with their contracts and
  `sdk/include/sqlite3.h` by `scripts/sqlite-api.py`. 44 are left out
  (the header's first comment names them): the system layer the library
  is, the VFS list and auto extensions, which would put one program's
  code under every other's, `sqlite3_test_control`, and what the build
  does not compile. The calls of `...` and a `va_list` go through seven
  `sqlite_v...` calls of the library, from the SDK's `sqlite3.c`;
  `sqlite3_config` answers `SQLITE_MISUSE` and `sqlite3_shutdown` does
  nothing - SQLite is one for every program.
- **C programs**: the SDK's start links weak stubs, which open the
  library at a program's first call; a program that compiles the
  amalgamation itself (`scripts/build-sqlite.sh`) keeps its own - its
  `PRAGMA compile_options` says `THREADSAFE=0` on RISC-V 64, where the
  library's says 1.
- **`C:test/csqlite`**: 184 checks through `sqlite3.h` - callbacks of
  `sqlite3_exec`, functions calling the library again from the database's
  stack, an aggregate, a collation, the hooks, the authorizer, blobs, a
  copy in steps, an expression 990 deep, closing with a statement left -
  pass on the three machines, on `RAM:` and `Work:`; `C:test/sqltest` and
  the acceptance (the same sha256 as 1.0's and the host's) with them.
- **`sqlite3_blob_close`** answers the code of the last read or write
  that failed, as SQLite has it; said in `CloseSQLBlob`'s contract.
- **sqllogictest**, 1.1's measure: sqlite.org hands its tarball only to
  a browser, so `scripts/fetch-sqllogictest.sh` clones the fossil
  repository (fossil has to be installed) and pins check-in
  `ab599cbdd0` of 7.10.2026. Its runner, five files taken unchanged, is
  built by `scripts/sqllogictest.sh`: on the host with the tree's
  `sqlite3.c`, all 622 files - 5,939,879 records, 1,480,844 of them
  skipped for SQLite by the corpus itself - pass in some 20 seconds; on
  PowerOS by `poweros-cc` against `sqlite3.h`, a 21 KB program whose
  SQLite is sqlite.library, with a slice of 37 files (36 MB, what fits
  beside the system on the System volume: `evidence`, `select1` to
  `select5`, two files of each kind of `index`, one of each group of
  `random`) - 175,912 records, 0 errors, each file's line the host's, on
  RISC-V 64, AArch64 and x86-64, four to five minutes each. The runner
  calls `sqlite3_test_control` for `-parameters optimizer=N` alone; on
  PowerOS it is said to fail, on the compiler's command line. One file
  of the corpus is empty (`index/view/10/slt_good_0.test`) and is left
  out of the slice.
- **The whole corpus on hardware**: on the NUC (x86-64, AMD), the 621
  files read from an SMB share (`SLT_AT=MEDIA:poweros/slt SLT_FILES=all
  scripts/sqllogictest.sh x64 <share>`, `Execute MEDIA:poweros/slt/run`)
  - 5,939,879 records, 0 errors, each file's line the host's, in under
  three minutes.
- **A database on SMB** (smbfs, the NUC's `MEDIA:`): `select1.test`,
  `C:test/csqlite` and `C:test/sqltest` - the record locks and two
  processes on one file among it - pass with their databases on the
  share, and the acceptance written there gives the host's sha256, its
  file read back on Linux, `PRAGMA integrity_check` "ok".

Still open:

- Whether `Flush` on FAT and on SMB writes through to the medium; posfs
  does, by `ACTION_FLUSH`. On SMB what is written arrives whole (the NUC,
  above), but no connection was cut under a transaction; no FAT volume
  was in the runs.
- The AArch64 chip of ARMv8.0 (`a64v80`, the CM4 and the Pi 4B): built,
  not run; on hardware.
- A check of the build that keeps the list of libc.library's calls above.
