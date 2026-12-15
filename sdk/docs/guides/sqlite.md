# Databases: sqlite.library

sqlite.library is SQLite 3.49.1 - its amalgamation, compiled unchanged
- with dos underneath: a database is one file on any volume, read and
written by SQL from any task, a program in Zig or in C. It is on the
64-bit machines alone - RISC-V 64, AArch64 and x86-64 -, beside
libc.library, which SQLite's few C calls go to.

Every call is in the library's [autodoc](../autodocs/sqlite.md); each
is the function of SQLite's C API its contract names, and SQLite's own
documentation of that function holds for it. This guide says how a
database is opened and asked, what the library does that SQLite leaves
to its system - files, locks, memory, its stack -, and the `SQL`
command.

## Opening a database and asking it

```zig
const sdk = @import("sdk");
const sqlite = sdk.sqlite;

const sl: *sdk.interface.sqlite.SQLiteBase = @ptrCast(sys.OpenLibrary(sqlite.SQLITENAME, 1) orelse return error.NoSQLite);
defer sys.CloseLibrary(sl.lib());

var code: i32 = 0;
const db = sl.OpenSQLDatabase("Work:notes.db", 0, &code) orelse return error.CannotOpen;
defer sl.CloseSQLDatabase(db);

if (sl.ExecuteSQL(db, "CREATE TABLE IF NOT EXISTS notes(day TEXT, body TEXT)", null) != sqlite.SQLITE_OK) {
    var message: ?[*:0]const u8 = null;
    _ = sl.SQLError(db, &message);
    // message: what failed, in SQLite's words
}

var statement: ?*sqlite.Statement = null;
_ = sl.PrepareSQL(db, "INSERT INTO notes VALUES (date('now'), ?1)", sqlite.SQL_TERMINATED, &statement, null);
_ = sl.BindSQLText(statement, 1, "bought milk", sqlite.SQL_TERMINATED);
_ = sl.StepSQL(statement); // SQLITE_DONE
sl.DisposeSQLStatement(statement);
```

Flags 0 open the file to be read and written, and make it when it is
not there; `SQLITE_OPEN_READONLY` only reads one that is.
`SQLITE_MEMORY_NAME` (`":memory:"`) is a database in memory alone, gone
when it is closed. A file that may not be written (its `w` bit off, or a
volume write-protected) is opened to be read, as SQLite's Unix layer
does, and a change to it fails with `SQLITE_READONLY`.

A statement runs by `StepSQL`: `SQLITE_ROW` with each row, whose columns
`GetSQLInteger`, `GetSQLNumber`, `GetSQLText` and `GetSQLBlob` read;
`SQLITE_DONE` at the end. `ResetSQL` makes it ready to run again with
the values bound; `ClearSQLBindings` makes them NULL. `ExecuteSQL` runs
every statement of a text in turn, and calls a hook - `object` the
statement, its columns read as from `StepSQL` - with each row; a hook
answering nonzero stops it with `SQLITE_ABORT`.

A database and its statements belong to no task: one task may open it
and another use it, and two tasks may call on the same database at
once - the second waits for the first's call. `CloseSQLDatabase`
disposes of the statements still there.

## Files and locks

The database is the file named, the rollback journal the same name and
`-journal` beside it, made at a transaction's first change and deleted
at its end. A temporary file SQLite asks for - for a large sort, a
`VACUUM`, a temporary table - is in `T:`, named `sqlite-<task>-<n>.tmp`,
and deleted when closed. A name
without a volume is in the caller's current directory.

Two databases on one file - in one task or two - keep each other out as
SQLite's locks say: readers together, one writer at a time, and the
writer's commit waits for the readers to finish. The locks are dos's
record locks (`LockRecord`) on the bytes SQLite's Unix layer locks,
which every file system here keeps; a lock goes when its handle is
closed. A database that finds the file locked
fails with `SQLITE_BUSY` at once; `SetSQLBusyTime` makes it try again
for as long as it is given.

A commit is on the medium when the call returns: the library has the
handler write its buffers out (`ACTION_FLUSH`) after the journal and
again after the file. A transaction cut off - the machine stopped, the
card pulled - leaves the journal, and the next database to open the
file plays it back and the file is as before the transaction. Write-ahead
logging is left out (`journal_mode=WAL` stays `delete`): it needs memory
shared between processes, which dos's files do not give.

## Memory, threads and the stack

SQLite's memory is exec's, from `AllocVec`, and belongs to the caller
as any other block of a library's would; it is given back when the
database or statement is. Its mutexes are exec's signal semaphores, so
a database and the library's caches are safe from any task.

SQLite recurses as deep as the SQL is nested, further than a task's
stack may go: each database has a stack of its own, a megabyte, and
every call on it runs there (`StackRun`). The caller's own stack needs
nothing beyond the call. An ordinary statement takes some 10 KB of it,
an expression 990 levels deep about 415 KB. An expression is refused past 1000 levels
(`SQLITE_ERROR`, "Expression tree is too large").

## Times and randomness

`date('now')` and its kin are UTC, from the system's clock and its zone
(utility's `DateToUtc`); `'localtime'` turns them into the zone's.
`random()` and `randomblob()` are a generator seeded from the clock and
the task.

## The SQL command

```
SQL Work:notes.db "SELECT day, body FROM notes ORDER BY day;" COLUMNS HEADER
```

`SQL DATABASE/A,STATEMENT/F,CSV/S,COLUMNS/S,HEADER/S,READONLY/S` runs
the statements and writes their rows - divided by `|`, as CSV (RFC
4180) or in columns. Without statements it reads them: `SQL> ` at a
console, a statement run when a line ends in `;`, and `.tables`,
`.schema`, `.mode`, `.headers` and `.quit`; from a file or pipe
(`SQL Work:notes.db <script.sql`) without a prompt. A failure is said
on the error stream and `SQL` ends with 10; Ctrl-C stops it with 5.

The shell takes `*` as its escape character, inside quotes too: write
`SELECT **` or name the columns, or put the statements in a file.

## C programs

This version has no `sqlite3.h`: SQLite's C API is not in the SDK, and
a C program that wants SQLite has none of the library's calls from C.
The plan (`docs/sqlite-todo.md`) brings a `sqlite3.h` whose calls are
the library's in 1.1, so that ported C code carries no copy of SQLite.
