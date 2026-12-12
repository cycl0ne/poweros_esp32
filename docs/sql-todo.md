# sql.library: the plan, not yet begun

A library in `LIBS:` that reads and writes SQLite databases and runs SQL on
them. Nothing of it is written: this file holds the plan as it stood on
11.12.2026, on the branch `sql.library`, and the one decision that is still
open.

## The open decision: what "a port of SQLite" means here

The tree has no C file and no libc; H.264, TLS and zlib are written in Zig.

| | A: SQLite's amalgamation built in | B: SQLite built anew in Zig |
|---|---|---|
| What | `sqlite3.c` fetched by a script, built into the library with `zig cc` | SQLite's architecture and file format, written in Zig |
| Compatibility | all of it, at once | file format 3 in full, the SQL dialect by stages |
| Work | small: the C library's calls it needs, a file layer on dos.library, a mutex on exec | large: some 30 to 40 thousand lines of Zig up to stage 1.3 (an estimate) |
| In this tree | the first C in it, some 400 to 700 KB of code | as every other library: autodocs, pools, host tests |
| Risk | whether Espressif's Zig builds C for Xtensa cleanly is untried; SQLite recurses, and a task's stack is small | a fault in writing damages a database, so reading comes first |

A stands or falls with a C library for PowerOS, which is being looked at on
its own. The rest of this file describes B; the API, `C:SQL` and the tests
hold for both.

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
- **Later:** functions and collations of the caller's through hooks, a
  time to wait for a busy database

## The parts (`src/disk/libs/sql/`)

- `file/`: files through dos.library (`Seek` with 64 bits, `SetFileSize`,
  `Flush`), locks through `LockRecord` on SQLite's own lock bytes, and
  `:memory:`
- `pager/`: a cache of pages with a fixed bound, the rollback journal in
  SQLite's format, transactions
- `btree/`: table and index trees, overflow pages, the free list,
  balancing
- `record/`: the record format, type affinity, comparison, the collations
  BINARY, NOCASE and RTRIM - byte for byte as SQLite has them, or an
  index made on one side is wrong on the other
- `parse/`: tokens and the parser, with a stack of its own in place of
  recursion
- `schema/`, `plan/`, `code/`: `sqlite_schema` read, names resolved, an
  index chosen, bytecode made
- `vm/`: the register machine, and the sorter, which spills to `T:`
- `func/`: the built-in functions and aggregates

Nothing recurses, and each database has a memory pool of its own, as a
JSON document has. What the library does not understand in a file (WAL,
WITHOUT ROWID, UTF-16) it refuses with an error that says so, and it never
writes into such a file.

## Stages

| Version | What | Checked by |
|---|---|---|
| 1.0 | Reading: any ordinary SQLite file opened; `SELECT` with `WHERE`, `ORDER BY`, `LIMIT`, expressions, functions, indexes used; the API; `C:SQL` | files `sqlite3` made, and its answers beside ours |
| 1.1 | Writing: the journal, transactions, `INSERT`, `UPDATE`, `DELETE`, `CREATE` and `DROP` of tables and indexes, locks between processes | `PRAGMA integrity_check` of the real `sqlite3`; the power cut at every write |
| 1.2 | Joins, `GROUP BY` and `HAVING`, aggregates, `DISTINCT`, subqueries, `UNION` and its kin | sqllogictest |
| 1.3 | Constraints, `ON CONFLICT`, foreign keys, views, triggers, `ALTER TABLE`, savepoints, `VACUUM`, the PRAGMAs | sqllogictest |
| 1.4 | `ANALYZE` and a planner that counts costs, `EXPLAIN`, CTEs, window functions, UPSERT, `RETURNING` | sqllogictest |
| 1.5 | WAL, the caller's functions and collations, date and JSON functions, WITHOUT ROWID | files taken both ways |

## Tests and what goes with it

- **Host tests** of every call through the jump table, and of each part
  on its own (the tree against a model, with random runs).
- **`scripts/fetch-sqllogictest.sh`**: SQLite's own corpus of tests, in
  the public domain, pinned by its sha256 into `toolchain/`; the tests
  skip it where it was not fetched, as css's and html's do.
- **`scripts/sql-compare.sh`**: files taken both ways against the host's
  `sqlite3`.
- **`C:test/SQL`** in QEMU on posfs, FAT and `RAM:`, two processes on one
  file among it.
- **`C:SQL`**: `SQL <database> [<statement>]`, a prompt without one; rows
  as a list, in columns or as CSV.
- **Documentation**: the autodocs, a guide `sdk/docs/guides/sql.md`,
  `modules.md`, the README.
- **Set**: `dev`, until a program of the desktop needs the library.

## To find out in stage 1.1

- Whether `Flush` on FAT and on SMB writes through to the medium; posfs
  does, by `ACTION_FLUSH`.
- Whether posfs keeps record locks; FAT, the flash file system, SMB and
  `RAM:` do. Where a handler has none, the library opens the file
  exclusively.
- The size of the page cache on the ESP32-S3 with its 8 MB of PSRAM: 64
  pages proposed, to be set by the caller.
