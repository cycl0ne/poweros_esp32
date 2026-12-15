// SPDX-License-Identifier: MIT
//! sqlite.library's types: SQLite's databases, read and written by SQL,
//! on the 64-bit machines.
//!
//! The library is SQLite itself - its amalgamation, unchanged, compiled
//! in - and the calls are SQLite's C API under PowerOS's names, each the
//! function of SQLite it says. The numbers are SQLite's own: a result
//! code, an open flag or a column's type here is the one sqlite.org
//! documents under the same name, so its documentation of SQL, of the
//! file format and of each code holds as it is.
//!
//! **A database** (`Database`) is one connection to one file, opened by
//! `OpenSQLDatabase` and closed by `CloseSQLDatabase`; `":memory:"` is a
//! database in memory alone. Any task may use any database, one call at
//! a time: a call made while another task is in one on the same database
//! waits for it. Two databases on one file - in two programs, or twice in
//! one - keep each other out by SQLite's locks, record locks of dos's on
//! the file (`LockRecord`), so a file is only ever written by one of them
//! at once.
//!
//! **A statement** (`Statement`) is one SQL statement compiled by
//! `PrepareSQL` and run by `StepSQL`, which answers a row at a time: the
//! row's columns are read with `GetSQLInteger`, `GetSQLNumber`,
//! `GetSQLText` and `GetSQLBlob` until the next step. The `?`, `?NNN`,
//! `:name`, `@name` and `$name` in its text are its parameters, given
//! values by the `BindSQL...` calls and numbered from 1. `ExecuteSQL`
//! runs a text of any number of statements in one call.
//!
//! **Names** of databases are dos's: `Work:data/notes.db`, or a name in
//! the current directory. The journal SQLite keeps beside a database is
//! the database's name with `-journal` after it. Temporary files go to
//! `T:`.
//!
//! **Text** is UTF-8 throughout, NUL-terminated where it is answered.
//!
//! **SQLite's own names** (1.1): every function of SQLite's C API the
//! library has is a call under its C name too - `sqlite3_open_v2`,
//! `sqlite3_create_function_v2` -, taking the same handles as the calls
//! above: a `Database` is SQLite's `sqlite3`, a `Statement` its
//! `sqlite3_stmt`. A C program reaches them through `sqlite3.h`, as SQLite
//! documents them.

pub const SQLITENAME = "sqlite.library";

/// The revision of sqlite.library 1 whose table this SDK has: what the
/// C names of a C program (`sdk/libc/sqlite3.zig`) are made for, and the
/// least such a program runs on.
pub const REVISION: u16 = 1;

/// A database connection, as `OpenSQLDatabase` answers it.
pub const Database = opaque {};
/// A compiled statement, as `PrepareSQL` answers it.
pub const Statement = opaque {};
/// A value an SQL function is handed (`sqlite3_value`).
pub const Value = opaque {};
/// What an SQL function answers through (`sqlite3_context`).
pub const Context = opaque {};
/// A blob opened to be read and written in place (`sqlite3_blob`).
pub const Blob = opaque {};
/// A copy of one database into another, under way (`sqlite3_backup`).
pub const Backup = opaque {};
/// A string SQLite builds (`sqlite3_str`).
pub const Str = opaque {};
/// One of SQLite's mutexes (`sqlite3_mutex`).
pub const Mutex = opaque {};
/// A file as SQLite's VFS has it open (`sqlite3_file`).
pub const File = opaque {};
/// A VFS (`sqlite3_vfs`).
pub const Vfs = opaque {};

/// What a function's hook (`CreateSQLFunction`) is handed as its message;
/// its object is the `Context` the result is set through.
pub const FunctionMessage = extern struct {
    /// `SQL_CALL` for a function called once a row, `SQL_STEP` for each
    /// row of an aggregate, `SQL_FINAL` when the aggregate is done.
    phase: u32,
    /// How many values: the arguments the function was called with; 0 at
    /// `SQL_FINAL`.
    count: i32,
    /// The arguments, read with the `GetSQLValue...` calls.
    values: [*]const *Value,
};

/// What a collation's hook (`CreateSQLCollation`) is handed as its
/// message: two texts, UTF-8, not NUL-terminated. The hook answers below
/// 0, 0 or above 0, as an `isize` in the `usize`, as the first sorts
/// before, with or after the second.
pub const CollationMessage = extern struct {
    first: [*]const u8,
    first_length: i32,
    second: [*]const u8,
    second_length: i32,
};

/// `FunctionMessage.phase`.
pub const SQL_CALL: u32 = 0;
pub const SQL_STEP: u32 = 1;
pub const SQL_FINAL: u32 = 2;

/// `CreateSQLFunction`'s flags: an aggregate, called with `SQL_STEP` and
/// `SQL_FINAL` rather than `SQL_CALL`.
pub const SQL_AGGREGATE: u32 = 0x0000_0001;
/// The same arguments always give the same answer: SQLite may use the
/// function in an index.
pub const SQLITE_DETERMINISTIC: u32 = 0x0000_0800;
/// Only from SQL at the top level, not from a trigger, view or the
/// schema.
pub const SQLITE_DIRECTONLY: u32 = 0x0008_0000;
/// Harmless wherever it is used.
pub const SQLITE_INNOCUOUS: u32 = 0x0020_0000;

/// `OpenSQLBlob`'s flags: the blob may be written.
pub const SQL_BLOB_WRITE: u32 = 0x0000_0001;

// --- opening -----------------------------------------------------------------

/// Read, never written; the file has to be there.
pub const SQLITE_OPEN_READONLY: u32 = 0x0000_0001;
/// Read and written; the file has to be there, unless with
/// `SQLITE_OPEN_CREATE`. A file that cannot be written is opened to be
/// read.
pub const SQLITE_OPEN_READWRITE: u32 = 0x0000_0002;
/// With `SQLITE_OPEN_READWRITE`: made when it is not there.
pub const SQLITE_OPEN_CREATE: u32 = 0x0000_0004;
/// The name is a URI (`file:data.db?mode=ro`), as SQLite reads one.
pub const SQLITE_OPEN_URI: u32 = 0x0000_0040;
/// A database in memory alone, whatever the name.
pub const SQLITE_OPEN_MEMORY: u32 = 0x0000_0080;
/// The codes of failures are the extended ones (`SQLITE_IOERR_READ` and
/// the like) where the primary ones would be answered.
pub const SQLITE_OPEN_EXRESCODE: u32 = 0x0200_0000;

/// A name for a database in memory alone.
pub const SQLITE_MEMORY_NAME = ":memory:";

// --- what a call answers -----------------------------------------------------

/// Done.
pub const SQLITE_OK: i32 = 0;
/// A failure of SQL or a missing database.
pub const SQLITE_ERROR: i32 = 1;
/// An error inside SQLite.
pub const SQLITE_INTERNAL: i32 = 2;
/// Refused: not allowed.
pub const SQLITE_PERM: i32 = 3;
/// Stopped by the caller - a hook of `ExecuteSQL` that answered nonzero.
pub const SQLITE_ABORT: i32 = 4;
/// The file is locked by another database: try again later.
pub const SQLITE_BUSY: i32 = 5;
/// A table is locked by another statement of the same database.
pub const SQLITE_LOCKED: i32 = 6;
/// No memory.
pub const SQLITE_NOMEM: i32 = 7;
/// A database opened to be read was to be written.
pub const SQLITE_READONLY: i32 = 8;
/// Interrupted.
pub const SQLITE_INTERRUPT: i32 = 9;
/// Reading or writing the file failed.
pub const SQLITE_IOERR: i32 = 10;
/// The file is damaged.
pub const SQLITE_CORRUPT: i32 = 11;
/// Not found.
pub const SQLITE_NOTFOUND: i32 = 12;
/// The disk is full.
pub const SQLITE_FULL: i32 = 13;
/// The file cannot be opened.
pub const SQLITE_CANTOPEN: i32 = 14;
/// A locking protocol error.
pub const SQLITE_PROTOCOL: i32 = 15;
/// The schema changed while a statement was compiled.
pub const SQLITE_SCHEMA: i32 = 17;
/// A string or blob too large.
pub const SQLITE_TOOBIG: i32 = 18;
/// A constraint was not met.
pub const SQLITE_CONSTRAINT: i32 = 19;
/// A value of the wrong type.
pub const SQLITE_MISMATCH: i32 = 20;
/// A call made wrongly: a null database or statement, a call out of
/// order.
pub const SQLITE_MISUSE: i32 = 21;
/// A parameter's number out of range.
pub const SQLITE_RANGE: i32 = 25;
/// The file is not a database.
pub const SQLITE_NOTADB: i32 = 26;
/// `StepSQL`: a row is ready to be read.
pub const SQLITE_ROW: i32 = 100;
/// `StepSQL`: the statement has run to its end.
pub const SQLITE_DONE: i32 = 101;

/// A code's primary part: the extended codes are the primary one with
/// more in the bits above.
pub const SQLITE_PRIMARY_MASK: i32 = 0xFF;

// --- what a column holds -----------------------------------------------------

pub const SQLITE_INTEGER: i32 = 1;
pub const SQLITE_FLOAT: i32 = 2;
pub const SQLITE_TEXT: i32 = 3;
pub const SQLITE_BLOB: i32 = 4;
pub const SQLITE_NULL: i32 = 5;

/// `PrepareSQL`'s and `BindSQLText`'s length for text that ends at its NUL.
pub const SQL_TERMINATED: i32 = -1;
