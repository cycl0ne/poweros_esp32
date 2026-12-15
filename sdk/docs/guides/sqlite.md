# Databases: sqlite.library

sqlite.library is SQLite 3.49.1 - its amalgamation, compiled unchanged
- with dos underneath: a database is one file on any volume, read and
written by SQL from any task, a program in Zig or in C. It is on the
64-bit machines alone - RISC-V 64, AArch64 and x86-64 -, beside
libc.library, which SQLite's few C calls go to.

Every call is in the library's [autodoc](../autodocs/sqlite.md); each
is the function of SQLite's C API its contract names, and SQLite's own
documentation of that function holds for it. Since 1.1 every function
of SQLite's C API the library has is a call under its own name too -
`sqlite3_open_v2`, `sqlite3_create_function_v2` -, and a C program
reaches them through `sqlite3.h`. This guide says how a database is
opened and asked, the caller's functions and collations, copies and
blobs, what the library does that SQLite leaves to its system - files,
locks, memory, its stack -, C programs, and the `SQL` command.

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

The handles are SQLite's own: a `sqlite.Database` is SQLite's
`sqlite3`, a `sqlite.Statement` its `sqlite3_stmt`, so the library's
calls and those under SQLite's names take the same ones -
`sl.sqlite3_trace_v2(db, ...)` on a database `OpenSQLDatabase` opened,
`GetSQLText` on a statement of `sqlite3_prepare_v3`'s.

A database and its statements belong to no task: one task may open it
and another use it, and two tasks may call on the same database at
once - the second waits for the first's call. `CloseSQLDatabase`
disposes of the statements still there.

## Functions and collations of the caller's

`CreateSQLFunction` makes an SQL function for one database, its body a
hook: called with a `sqlite.Context` as its object and a
`sqlite.FunctionMessage` - the arguments, `values[0]` and on - as its
message. It reads them with `GetSQLValueInteger`, `GetSQLValueNumber`,
`GetSQLValueText`, `GetSQLValueBlob` and `GetSQLValueType`, and answers
with one of the `SetSQLResult...` calls: `SetSQLResultError` makes the
statement stop with the message and code given.

```zig
fn half(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const sl: *SQLiteBase = @ptrCast(@alignCast(hook.data.?));
    const call: *sqlite.FunctionMessage = @ptrCast(@alignCast(message.?));
    sl.SetSQLResultNumber(@ptrCast(object), sl.GetSQLValueNumber(call.values[0]) / 2);
    return 0;
}

var hook: utility.Hook = .{ .entry = &half, .data = sl };
_ = sl.CreateSQLFunction(db, "half", 1, sqlite.SQLITE_DETERMINISTIC, &hook);
// SELECT half(price) FROM items
```

With `SQL_AGGREGATE` the function is an aggregate, as `sum` is: the hook
is called with `phase` `SQL_STEP` for each row of a group and
`SQL_FINAL` at its end, and keeps what it adds up in
`GetSQLAggregate(context, bytes)` - memory zeroed at the group's first
row, the same at each call after. `CreateSQLCollation` makes an order
for `ORDER BY ... COLLATE name` and for indexes: its hook gets two texts
in a `sqlite.CollationMessage` and answers below, at or above 0. A hook
runs on the database's stack inside the step that called it, and may
call the library again with the same database; it stays the caller's
until the function is replaced, taken away (a null hook) or the
database closed.

## Copies and blobs

`BackupSQLDatabase(db, null, source, null)` copies one database whole
into another, page for page, in one transaction of the destination's: a
database in memory written to a file, a file read into memory. A copy
in steps - a few pages at a time while others use the source - is
SQLite's `sqlite3_backup_init`, `sqlite3_backup_step` and
`sqlite3_backup_finish`.

`OpenSQLBlob` opens one value of a row - a blob or text - to be read and
written where it is in the file, a part at a time: `ReadSQLBlob`,
`WriteSQLBlob` (with `SQL_BLOB_WRITE`), `GetSQLBlobSize`, `MoveSQLBlob`
to the same column of another row, `CloseSQLBlob`. Its size stays what
it was; `zeroblob(n)` in an `INSERT` makes room to write into.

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

A C program includes `<sqlite3.h>` and calls SQLite as SQLite documents
it, with nothing of SQLite in the program: the SDK's start links a stub
for each function, which jumps into sqlite.library. The library is
opened at the program's first call of one and closed when it ends; a
program that calls none never opens it. Where the library cannot be
opened - or is older than 1.1 - the program ends at that call, with a
line on its error stream and 20.

```c
#include <stdio.h>
#include <sqlite3.h>

int main(void)
{
    sqlite3 *db;
    sqlite3_stmt *statement;

    if (sqlite3_open("Work:notes.db", &db) != SQLITE_OK) return 10;
    sqlite3_prepare_v2(db, "SELECT day, body FROM notes ORDER BY day", -1, &statement, NULL);
    while (sqlite3_step(statement) == SQLITE_ROW)
        printf("%s %s\n", sqlite3_column_text(statement, 0), sqlite3_column_text(statement, 1));
    sqlite3_finalize(statement);
    return sqlite3_close(db);
}
```

`sqlite3.h` is SQLite 3.49.1's own header, its comments taken out and
the functions the library does not have left out - its first comment
names them: the extension loading and the VFS list,
`sqlite3_test_control`, and the parts the amalgamation compiles only on
request (`sqlite3_unlock_notify`, the snapshot and pre-update calls,
column metadata). The calls of the write-ahead log are there, and do
nothing: a database stays in its rollback journal's mode. `sqlite3_config` answers `SQLITE_MISUSE`:
SQLite is one for every program, configured by the library, and so are
the heap limits and the shared cache - a program that sets one sets it
for all. `sqlite3_shutdown` answers `SQLITE_OK` and does nothing.
`sqlite3_mprintf`, `sqlite3_db_config` and the other calls of `...` are
in the SDK's `sqlite3.c`, which hands the library their `va_list`.

Callbacks - `sqlite3_exec`'s, a function's `xFunc`, a collation, the
hooks, a virtual table's module - are the program's code, called on the
database's stack, a megabyte, whatever stack `main` has. A program that
compiles the amalgamation into itself keeps its own SQLite: the stubs
are weak, and give way to it.
