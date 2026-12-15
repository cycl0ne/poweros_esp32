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

pub const SQLITENAME = "sqlite.library";

/// A database connection, as `OpenSQLDatabase` answers it.
pub const Database = opaque {};
/// A compiled statement, as `PrepareSQL` answers it.
pub const Statement = opaque {};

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
