# sqlite.library

sqlite.library's functions: SQLite's databases, opened by any task and
read and written by SQL (sdk.sqlite). Open it with
OpenLibrary("sqlite.library", 1). SQLite itself is in it, unchanged;
each call is the function of SQLite's C API its contract names. On the
64-bit machines alone.

Generated from the source by `./zig build autodoc`.

## Index

- [BindSQLBlob](#bindsqlblob) - Gives a parameter bytes, as a blob.
- [BindSQLInteger](#bindsqlinteger) - Gives a parameter a whole number.
- [BindSQLNull](#bindsqlnull) - Makes a parameter NULL.
- [BindSQLNumber](#bindsqlnumber) - Gives a parameter a floating-point number.
- [BindSQLText](#bindsqltext) - Gives a parameter text.
- [ClearSQLBindings](#clearsqlbindings) - Makes every parameter of a statement NULL.
- [CloseSQLDatabase](#closesqldatabase) - Closes a database and disposes of its statements.
- [CountSQLChanges](#countsqlchanges) - Answers how many rows a database's last change changed.
- [CountSQLColumns](#countsqlcolumns) - Answers how many columns a statement's rows have.
- [CountSQLParameters](#countsqlparameters) - Answers the largest number of a statement's parameters.
- [DisposeSQLStatement](#disposesqlstatement) - Gives a statement back.
- [ExecuteSQL](#executesql) - Runs every statement of a text, a hook called with each row.
- [FindSQLParameter](#findsqlparameter) - Answers the number of a parameter by its name.
- [GetSQLBlob](#getsqlblob) - Answers a column of the row as bytes.
- [GetSQLColumnName](#getsqlcolumnname) - Answers the name of a statement's column.
- [GetSQLColumnType](#getsqlcolumntype) - Answers what a column of the row holds.
- [GetSQLInteger](#getsqlinteger) - Answers a column of the row as a whole number.
- [GetSQLNumber](#getsqlnumber) - Answers a column of the row as a floating-point number.
- [GetSQLText](#getsqltext) - Answers a column of the row as text.
- [GetSQLiteVersion](#getsqliteversion) - Answers the version of SQLite in the library.
- [LastSQLRowID](#lastsqlrowid) - Answers the row ID of the row a database last inserted.
- [OpenSQLDatabase](#opensqldatabase) - Opens a database file, or makes one.
- [PrepareSQL](#preparesql) - Compiles the first SQL statement of a text.
- [ResetSQL](#resetsql) - Makes a statement ready to run again from its start.
- [SQLError](#sqlerror) - Says what a database's last call failed with.
- [SetSQLBusyTime](#setsqlbusytime) - Sets how long a database waits for a file another one has locked.
- [StepSQL](#stepsql) - Runs a statement to its next row.

## BindSQLBlob

Gives a parameter bytes, as a blob.

**SYNOPSIS**

```zig
fn BindSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, data: ?*const anyopaque, length: i32) i32
```

**SINCE**

1.0. LVO -76.

**INPUTS**

- `statement`: the statement.
- `index`: the parameter's number, from 1: a `?` the next number,
  `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
- `data`: the bytes; null for `length` zero bytes.
- `length`: how many.

**RESULT**

`SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
parameter of; `SQLITE_MISUSE` for a null statement, or one in the
middle of its rows - reset it first.
`SQLITE_NOMEM` without memory for the copy; `SQLITE_TOOBIG` for a blob
larger than SQLite takes.

**BEHAVIOR**

`sqlite3_bind_blob` with `SQLITE_TRANSIENT`, the bytes copied before
the call answers; `sqlite3_bind_zeroblob` for null `data`. A length
below 0 is 0.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The bytes stay the caller's, and may go once the call answers.

**BUGS**

None known.

**SEE ALSO**

`BindSQLText`, `GetSQLBlob`

## BindSQLInteger

Gives a parameter a whole number.

**SYNOPSIS**

```zig
fn BindSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, value: i64) i32
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `statement`: the statement.
- `index`: the parameter's number, from 1: a `?` the next number,
  `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
- `value`: the number.

**RESULT**

`SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
parameter of; `SQLITE_MISUSE` for a null statement, or one in the
middle of its rows - reset it first.

**BEHAVIOR**

`sqlite3_bind_int64`. The value is the parameter's until it is given
another, or `ClearSQLBindings` makes it NULL.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`BindSQLNumber`, `BindSQLText`, `FindSQLParameter`

## BindSQLNull

Makes a parameter NULL.

**SYNOPSIS**

```zig
fn BindSQLNull(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32) i32
```

**SINCE**

1.0. LVO -80.

**INPUTS**

- `statement`: the statement.
- `index`: the parameter's number, from 1: a `?` the next number,
  `?NNN` the number NNN, a name the number `FindSQLParameter` answers.

**RESULT**

`SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
parameter of; `SQLITE_MISUSE` for a null statement, or one in the
middle of its rows - reset it first.

**BEHAVIOR**

`sqlite3_bind_null`. A parameter nothing was bound to is NULL
already.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`ClearSQLBindings`

## BindSQLNumber

Gives a parameter a floating-point number.

**SYNOPSIS**

```zig
fn BindSQLNumber(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, value: f64) i32
```

**SINCE**

1.0. LVO -68.

**INPUTS**

- `statement`: the statement.
- `index`: the parameter's number, from 1: a `?` the next number,
  `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
- `value`: the number.

**RESULT**

`SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
parameter of; `SQLITE_MISUSE` for a null statement, or one in the
middle of its rows - reset it first.

**BEHAVIOR**

`sqlite3_bind_double`. A NaN is bound as NULL, as SQLite has it.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`BindSQLInteger`, `GetSQLNumber`

## BindSQLText

Gives a parameter text.

**SYNOPSIS**

```zig
fn BindSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, index: i32, text: [*]const u8, length: i32) i32
```

**SINCE**

1.0. LVO -72.

**INPUTS**

- `statement`: the statement.
- `index`: the parameter's number, from 1: a `?` the next number,
  `?NNN` the number NNN, a name the number `FindSQLParameter` answers.
- `text`: UTF-8.
- `length`: its bytes; `SQL_TERMINATED` (or any number below 0) for
  text that ends at its NUL.

**RESULT**

`SQLITE_OK`; `SQLITE_RANGE` for a number the statement has no
parameter of; `SQLITE_MISUSE` for a null statement, or one in the
middle of its rows - reset it first.
`SQLITE_NOMEM` without memory for the copy; `SQLITE_TOOBIG` for text
longer than SQLite takes (1 000 000 000 bytes).

**BEHAVIOR**

`sqlite3_bind_text` with `SQLITE_TRANSIENT`: the text is copied
before the call answers. A NUL inside the first `length` bytes is
kept, and is part of the value.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The text stays the caller's, and may go once the call answers.

**BUGS**

None known.

**SEE ALSO**

`BindSQLBlob`, `GetSQLText`

## ClearSQLBindings

Makes every parameter of a statement NULL.

**SYNOPSIS**

```zig
fn ClearSQLBindings(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `statement`: the statement.

**RESULT**

`SQLITE_OK`; `SQLITE_MISUSE` for a null statement.

**BEHAVIOR**

`sqlite3_clear_bindings`. What a parameter was given goes; a statement
in the middle of its rows is not reset by it.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`ResetSQL`, `BindSQLNull`

## CloseSQLDatabase

Closes a database and disposes of its statements.

**SYNOPSIS**

```zig
fn CloseSQLDatabase(base: *SQLiteBase, database: ?*sqlite.Database) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `database`: as `OpenSQLDatabase` answered it; null does nothing.

**RESULT**

None.

**BEHAVIOR**

Every statement of the database not yet disposed of is (`sqlite3_finalize`),
a transaction left open is rolled back, and the connection is closed
(`sqlite3_close`): the file and its locks are given back, and so is
every byte of memory the database had.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  for the file's handler.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**OWNERSHIP**

The database and its statements are gone when the call answers: no
other task may be in a call on them, or start one.

**BUGS**

None known.

**SEE ALSO**

`OpenSQLDatabase`, `DisposeSQLStatement`

## CountSQLChanges

Answers how many rows a database's last change changed.

**SYNOPSIS**

```zig
fn CountSQLChanges(base: *SQLiteBase, database: ?*sqlite.Database) i64
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `database`: the database.

**RESULT**

How many rows the most recent `INSERT`, `UPDATE` or `DELETE` that
ran to its end changed, inserted or deleted; 0 for a null
database.

**BEHAVIOR**

`sqlite3_changes64`: the rows of the statement itself, not those its
triggers or foreign keys changed beside them.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`LastSQLRowID`, `StepSQL`

## CountSQLColumns

Answers how many columns a statement's rows have.

**SYNOPSIS**

```zig
fn CountSQLColumns(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
```

**SINCE**

1.0. LVO -92.

**INPUTS**

- `statement`: the statement.

**RESULT**

The number of columns; 0 for a statement that answers no rows -
an `INSERT`, a `CREATE` - and for a null statement.

**BEHAVIOR**

`sqlite3_column_count`: known once the statement is compiled, before
it runs.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`GetSQLColumnName`, `GetSQLColumnType`

## CountSQLParameters

Answers the largest number of a statement's parameters.

**SYNOPSIS**

```zig
fn CountSQLParameters(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
```

**SINCE**

1.0. LVO -88.

**INPUTS**

- `statement`: the statement.

**RESULT**

The highest parameter number; 0 for a statement without parameters
and for a null statement.

**BEHAVIOR**

`sqlite3_bind_parameter_count`. With `?NNN` in the text numbers may
be left out: `?3` alone makes 3.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`FindSQLParameter`

## DisposeSQLStatement

Gives a statement back.

**SYNOPSIS**

```zig
fn DisposeSQLStatement(base: *SQLiteBase, statement: ?*sqlite.Statement) void
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `statement`: the statement; null does nothing.

**RESULT**

None.

**BEHAVIOR**

`sqlite3_finalize`: the statement is stopped where it is - a change
it was making is rolled back, unless it ran to its end - and freed.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The statement is gone when the call answers, and so is every text and
blob its columns answered. The statement `ExecuteSQL` hands its hook is
the library's, and is not given back by this call.

**BUGS**

None known.

**SEE ALSO**

`PrepareSQL`, `CloseSQLDatabase`

## ExecuteSQL

Runs every statement of a text, a hook called with each row.

**SYNOPSIS**

```zig
fn ExecuteSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*:0]const u8, hook: ?*utility.Hook) i32
```

**SINCE**

1.0. LVO -120.

**INPUTS**

- `database`: the database.
- `text`: SQL, any number of statements, `;` between them.
- `hook`: called for each row a statement answers, with the statement
  as its object and no message; null when the rows are not wanted.

**RESULT**

`SQLITE_OK` when every statement ran to its end. Otherwise the first
failure, the statements after it not run - its text in `SQLError` -,
`SQLITE_ABORT` when the hook answered nonzero, and `SQLITE_MISUSE` for
a null database.

**BEHAVIOR**

What `sqlite3_exec` does, the hook given the statement rather than
the row as text: it reads the columns with the `GetSQL...` calls,
`CountSQLColumns` and `GetSQLColumnName`, as of a statement of its
own, and answers 0 to go on. A statement is compiled, run to its end
and given back before the next is compiled, so one may change what
the next one finds - `CREATE TABLE`, then `INSERT` into it.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  for the file's handler.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**OWNERSHIP**

The statement the hook gets is the library's, for the call: not to be
kept, disposed of, reset or stepped.

**EXAMPLES**

```zig
fn row(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = message;
    const sl: *SQLiteBase = @ptrCast(@alignCast(hook.data.?));
    const name = sl.GetSQLText(@ptrCast(object), 0, null) orelse "";
    ...
    return 0;
}
var hook: utility.Hook = .{ .entry = &row, .data = sl };
_ = sl.ExecuteSQL(db, "CREATE TABLE t(name); INSERT INTO t VALUES ('one'); SELECT name FROM t;", &hook);
```

**BUGS**

None known.

**SEE ALSO**

`PrepareSQL`, `StepSQL`, `SQLError`

## FindSQLParameter

Answers the number of a parameter by its name.

**SYNOPSIS**

```zig
fn FindSQLParameter(base: *SQLiteBase, statement: ?*sqlite.Statement, name: [*:0]const u8) i32
```

**SINCE**

1.0. LVO -84.

**INPUTS**

- `statement`: the statement.
- `name`: the name as the text has it, its first character with it:
  `":title"`, `"@title"`, `"$title"`, `"?7"`.

**RESULT**

The parameter's number, from 1; 0 when the statement has no
parameter of that name, and for a null statement.

**BEHAVIOR**

`sqlite3_bind_parameter_index`. The name is compared byte for
byte.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`CountSQLParameters`, `BindSQLText`

## GetSQLBlob

Answers a column of the row as bytes.

**SYNOPSIS**

```zig
fn GetSQLBlob(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) ?*const anyopaque
```

**SINCE**

1.0. LVO -116.

**INPUTS**

- `statement`: the statement, its last step answered `SQLITE_ROW`.
- `column`: the column, from 0.
- `length`: set to the count of bytes; null when that is not
  wanted.

**RESULT**

The bytes: a blob's, text's without a NUL, a number's as SQL writes
it. Null for NULL, for a blob of no bytes, without memory, and for a
null statement, `length` then 0.

**BEHAVIOR**

`sqlite3_column_blob`, then `sqlite3_column_bytes`.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The statement's: good until its next step, reset or disposal, or the
next `GetSQLText` of the same column.

**BUGS**

None known.

**SEE ALSO**

`GetSQLText`, `BindSQLBlob`

## GetSQLColumnName

Answers the name of a statement's column.

**SYNOPSIS**

```zig
fn GetSQLColumnName(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) ?[*:0]const u8
```

**SINCE**

1.0. LVO -96.

**INPUTS**

- `statement`: the statement.
- `column`: the column, from 0.

**RESULT**

The name, UTF-8; null past the last column, without memory, and for
a null statement.

**BEHAVIOR**

`sqlite3_column_name`: the `AS` name a column was given, or else
SQLite's own for it - the column's name for a column of a table, the
expression's text for an expression.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The statement's, until it is compiled again or disposed of.

**BUGS**

None known.

**SEE ALSO**

`CountSQLColumns`

## GetSQLColumnType

Answers what a column of the row holds.

**SYNOPSIS**

```zig
fn GetSQLColumnType(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) i32
```

**SINCE**

1.0. LVO -100.

**INPUTS**

- `statement`: the statement, its last step answered `SQLITE_ROW`.
- `column`: the column, from 0.

**RESULT**

`SQLITE_INTEGER`, `SQLITE_FLOAT`, `SQLITE_TEXT`, `SQLITE_BLOB` or
`SQLITE_NULL`; `SQLITE_NULL` past the last column and for a null
statement.

**BEHAVIOR**

`sqlite3_column_type`: what the value is, not the column's declared
type - one column holds values of any kind, row by row. Ask before
another `GetSQL...` call on the column: reading a number as text
makes it text.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`GetSQLInteger`, `GetSQLText`

## GetSQLInteger

Answers a column of the row as a whole number.

**SYNOPSIS**

```zig
fn GetSQLInteger(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) i64
```

**SINCE**

1.0. LVO -104.

**INPUTS**

- `statement`: the statement, its last step answered `SQLITE_ROW`.
- `column`: the column, from 0.

**RESULT**

The value as a whole number: a float cut toward zero (to the
nearest end for one too large), text read as SQL reads a number at
its start, 0 for NULL, a blob or text without one; 0 for a null
statement.

**BEHAVIOR**

`sqlite3_column_int64`.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`GetSQLNumber`, `GetSQLColumnType`

## GetSQLNumber

Answers a column of the row as a floating-point number.

**SYNOPSIS**

```zig
fn GetSQLNumber(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32) f64
```

**SINCE**

1.0. LVO -108.

**INPUTS**

- `statement`: the statement, its last step answered `SQLITE_ROW`.
- `column`: the column, from 0.

**RESULT**

The value as a double: a whole number converted, text read as SQL
reads a number at its start, 0 for NULL, a blob or text without one;
0 for a null statement.

**BEHAVIOR**

`sqlite3_column_double`.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`GetSQLInteger`, `GetSQLColumnType`

## GetSQLText

Answers a column of the row as text.

**SYNOPSIS**

```zig
fn GetSQLText(base: *SQLiteBase, statement: ?*sqlite.Statement, column: i32, length: ?*i32) ?[*:0]const u8
```

**SINCE**

1.0. LVO -112.

**INPUTS**

- `statement`: the statement, its last step answered `SQLITE_ROW`.
- `column`: the column, from 0.
- `length`: set to the text's bytes, without its NUL; null when that
  is not wanted.

**RESULT**

The text, UTF-8, with a NUL after it: a number written as SQL writes
it, a blob's bytes as they are. Null for NULL, without memory, and for
a null statement, `length` then 0.

**BEHAVIOR**

`sqlite3_column_text`, then `sqlite3_column_bytes`. A number read
as text is text from then on in this row: `GetSQLColumnType` answers
`SQLITE_TEXT` for it. Text may hold a NUL of its own; the length
counts past it.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**OWNERSHIP**

The statement's: good until its next step, reset or disposal, or the
next `GetSQLBlob` of the same column.

**BUGS**

None known.

**SEE ALSO**

`GetSQLBlob`, `GetSQLColumnType`, `BindSQLText`

## GetSQLiteVersion

Answers the version of SQLite in the library.

**SYNOPSIS**

```zig
fn GetSQLiteVersion(base: *SQLiteBase) [*:0]const u8
```

**SINCE**

1.0. LVO -124.

**INPUTS**

None.

**RESULT**

SQLite's version, "3.49.1" for instance.

**BEHAVIOR**

`sqlite3_libversion`. The library's own version is its `Version`;
this is the version of SQLite inside it, which says what SQL and
which file formats it knows.

**CONTEXT**

- Waits: no.
- Interrupts: not from an interrupt.
- Locks: none needed.
- Process: a Task will do.

**OWNERSHIP**

The library's text, for as long as the library is open.

**BUGS**

None known.

**SEE ALSO**

`OpenSQLDatabase`

## LastSQLRowID

Answers the row ID of the row a database last inserted.

**SYNOPSIS**

```zig
fn LastSQLRowID(base: *SQLiteBase, database: ?*sqlite.Database) i64
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `database`: the database.

**RESULT**

The `rowid` of the row the database's most recent `INSERT` into a
table with row IDs made, by any task; 0 before any, and for a null
database.

**BEHAVIOR**

`sqlite3_last_insert_rowid`. An `INSERT` that failed leaves it as it
was; so does one made by a trigger, once the statement that ran the
trigger is done.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`CountSQLChanges`, `StepSQL`

## OpenSQLDatabase

Opens a database file, or makes one.

**SYNOPSIS**

```zig
fn OpenSQLDatabase(base: *SQLiteBase, name: [*:0]const u8, flags: u32, code: ?*i32) ?*sqlite.Database
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `name`: the file, by dos's name (`Work:data/notes.db`, or a name
  in the current directory); `":memory:"` for a database in memory
  alone, `""` for one in a temporary file of its own.
- `flags`: `SQLITE_OPEN_READONLY`, or `SQLITE_OPEN_READWRITE` with or
  without `SQLITE_OPEN_CREATE`; with them `SQLITE_OPEN_URI`,
  `SQLITE_OPEN_MEMORY` and `SQLITE_OPEN_EXRESCODE`. 0 is
  `SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE`, as `sqlite3_open` has
  it.
- `code`: set to `SQLITE_OK`, or to why the database could not be
  opened; null when that is not wanted.

**RESULT**

The database, to be closed with `CloseSQLDatabase`. Null when it
cannot be opened: `SQLITE_CANTOPEN` for a file that is not there or
cannot be made, `SQLITE_NOMEM` without memory, `SQLITE_MISUSE` for
flags that are none of the three, in `code`.

**BEHAVIOR**

`sqlite3_open_v2` with SQLite's own VFS for PowerOS. The name is
made whole from the caller's current directory, so the journal SQLite
keeps beside it while it writes - its name with `-journal` after it -
is found again from anywhere. The file is not read yet: a file that
is not a database says so at the first statement that reads it
(`SQLITE_NOTADB`). A file whose protection forbids writing is opened
to be read. Other flags than the ones above are left out.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  for the file's handler.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**OWNERSHIP**

The database is the caller's until `CloseSQLDatabase`. Any task may
use it, one call at a time; the name stays the caller's.

**EXAMPLES**

```zig
var code: i32 = 0;
const db = sl.OpenSQLDatabase("RAM:notes.db", 0, &code) orelse return code;
defer sl.CloseSQLDatabase(db);
```

**BUGS**

None known.

**SEE ALSO**

`CloseSQLDatabase`, `SQLError`, `PrepareSQL`, `ExecuteSQL`

## PrepareSQL

Compiles the first SQL statement of a text.

**SYNOPSIS**

```zig
fn PrepareSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*]const u8, length: i32, statement: *?*sqlite.Statement, rest: ?*?[*]const u8) i32
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `database`: the database it is compiled for.
- `text`: SQL, UTF-8.
- `length`: its bytes; `SQL_TERMINATED` (or any number below 0) for
  text that ends at its NUL. A NUL ends the text in any case.
- `statement`: set to the statement, or to null.
- `rest`: set past the end of the statement compiled, where the next
  one in the text begins; null when that is not wanted.

**RESULT**

`SQLITE_OK`, the statement in `statement` - null there when the
text holds none, only blanks or comments. Otherwise SQLite's code,
`statement` null: `SQLITE_ERROR` for SQL that is wrong, with its text
in `SQLError`; `SQLITE_MISUSE` for a null database.

**BEHAVIOR**

`sqlite3_prepare_v2`. The tables and columns are looked up in the
database's schema, which is read for the first time here if it has not
been. The statement is compiled again of itself when the schema
changes before it runs. Nesting is as deep as SQLite allows it - an
expression 1000 deep -, on the database's own stack, whatever is left
of the caller's.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  for the file's handler.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**OWNERSHIP**

The statement is the caller's, given back with `DisposeSQLStatement`,
or with its database by `CloseSQLDatabase`. The text stays the
caller's: the statement keeps a copy.

**BUGS**

None known.

**SEE ALSO**

`StepSQL`, `DisposeSQLStatement`, `ExecuteSQL`

## ResetSQL

Makes a statement ready to run again from its start.

**SYNOPSIS**

```zig
fn ResetSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `statement`: the statement.

**RESULT**

`SQLITE_OK`; the failure of the statement's last step, if it
failed; `SQLITE_MISUSE` for a null statement.

**BEHAVIOR**

`sqlite3_reset`. The values bound to the parameters are kept;
`ClearSQLBindings` makes them NULL. A statement left in the middle of
its rows holds the database's file locked for reading until it is
reset, run to its end, or disposed of.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`StepSQL`, `ClearSQLBindings`

## SQLError

Says what a database's last call failed with.

**SYNOPSIS**

```zig
fn SQLError(base: *SQLiteBase, database: ?*sqlite.Database, message: ?*?[*:0]const u8) i32
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `database`: the database.
- `message`: set to SQLite's text of the failure, in English; null
  when that is not wanted.

**RESULT**

The code of the database's last call - of `OpenSQLDatabase`'s
statements and of the calls with a statement of it - that failed:
`SQLITE_OK` after one that did not, `SQLITE_MISUSE` for a null
database. The extended code when the database was opened with
`SQLITE_OPEN_EXRESCODE`.

**BEHAVIOR**

`sqlite3_errcode` and `sqlite3_errmsg`. The text is the database's
and stays until its next call; "not an error" with `SQLITE_OK`. A
stop asked for by `ExecuteSQL`'s hook is no failure of SQLite's, and
is not what this answers.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`OpenSQLDatabase`, `StepSQL`, `ExecuteSQL`

## SetSQLBusyTime

Sets how long a database waits for a file another one has locked.

**SYNOPSIS**

```zig
fn SetSQLBusyTime(base: *SQLiteBase, database: ?*sqlite.Database, milliseconds: u32) i32
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `database`: the database.
- `milliseconds`: how long; 0 not at all.

**RESULT**

`SQLITE_OK`; `SQLITE_MISUSE` for a null database.

**BEHAVIOR**

`sqlite3_busy_timeout`. A statement that finds the file locked by
another database - in another program, or in this one - tries again,
sleeping between the tries, until the time has run out, and only
then answers `SQLITE_BUSY`. 0, the default, answers it at once.

**CONTEXT**

- Waits: for another task in a call on the same database.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back.
- Process: a Task will do.

**BUGS**

None known.

**SEE ALSO**

`StepSQL`, `ExecuteSQL`

## StepSQL

Runs a statement to its next row.

**SYNOPSIS**

```zig
fn StepSQL(base: *SQLiteBase, statement: ?*sqlite.Statement) i32
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `statement`: the statement.

**RESULT**

`SQLITE_ROW` when a row is ready, its columns to be read with the
`GetSQL...` calls; `SQLITE_DONE` when the statement has run to its
end. Otherwise why it stopped - `SQLITE_BUSY` when the file is locked
by another database and `SetSQLBusyTime`'s time has run out,
`SQLITE_CONSTRAINT`, `SQLITE_ERROR` and the rest, the text in
`SQLError` - and `SQLITE_MISUSE` for a null statement.

**BEHAVIOR**

`sqlite3_step`. A statement that changes the database does all its
work at its first step, which answers `SQLITE_DONE`. A statement that
answered `SQLITE_DONE` or a failure is run again from its start by the
next step; `ResetSQL` does that sooner. Outside a transaction of its
own, a statement that writes is its own transaction, written to the
file and its journal by the time it is done.

**CONTEXT**

- Waits: yes: for another task in a call on the same database, and
  for the file's handler.
- Interrupts: not from an interrupt.
- Locks: the database's semaphore, taken and given back; none may be
  held around it that another caller of the database waits for.
- Process: a Task will do; a Process for a name relative to its
  current directory.

**EXAMPLES**

```zig
while (sl.StepSQL(stmt) == sqlite.SQLITE_ROW) {
    const title = sl.GetSQLText(stmt, 0, null) orelse "";
    ...
}
```

**BUGS**

None known.

**SEE ALSO**

`PrepareSQL`, `ResetSQL`, `GetSQLText`, `SetSQLBusyTime`
