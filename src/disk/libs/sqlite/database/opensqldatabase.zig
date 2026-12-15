// SPDX-License-Identifier: MIT
//! OpenSQLDatabase: opens a database file, or makes one.

const sdk = @import("sdk");
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Opens a database file, or makes one.
///
/// SYNOPSIS:
/// ```zig
/// fn OpenSQLDatabase(base: *SQLiteBase, name: [*:0]const u8, flags: u32, code: ?*i32) ?*sqlite.Database
/// ```
///
/// SINCE: 1.0. LVO -20.
///
/// INPUTS:
/// - `name`: the file, by dos's name (`Work:data/notes.db`, or a name
///   in the current directory); `":memory:"` for a database in memory
///   alone, `""` for one in a temporary file of its own.
/// - `flags`: `SQLITE_OPEN_READONLY`, or `SQLITE_OPEN_READWRITE` with or
///   without `SQLITE_OPEN_CREATE`; with them `SQLITE_OPEN_URI`,
///   `SQLITE_OPEN_MEMORY` and `SQLITE_OPEN_EXRESCODE`. 0 is
///   `SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE`, as `sqlite3_open` has
///   it.
/// - `code`: set to `SQLITE_OK`, or to why the database could not be
///   opened; null when that is not wanted.
///
/// RESULT:
/// The database, to be closed with `CloseSQLDatabase`. Null when it
/// cannot be opened: `SQLITE_CANTOPEN` for a file that is not there or
/// cannot be made, `SQLITE_NOMEM` without memory, `SQLITE_MISUSE` for
/// flags that are none of the three, in `code`.
///
/// BEHAVIOR:
/// `sqlite3_open_v2` with SQLite's own VFS for PowerOS. The name is
/// made whole from the caller's current directory, so the journal SQLite
/// keeps beside it while it writes - its name with `-journal` after it -
/// is found again from anywhere. The file is not read yet: a file that
/// is not a database says so at the first statement that reads it
/// (`SQLITE_NOTADB`). A file whose protection forbids writing is opened
/// to be read. Other flags than the ones above are left out.
///
/// CONTEXT:
/// - Waits: yes: for another task in a call on the same database, and
///   for the file's handler.
/// - Interrupts: not from an interrupt.
/// - Locks: the database's semaphore, taken and given back; none may be
///   held around it that another caller of the database waits for.
/// - Process: a Task will do; a Process for a name relative to its
///   current directory.
///
/// OWNERSHIP:
/// The database is the caller's until `CloseSQLDatabase`. Any task may
/// use it, one call at a time; the name stays the caller's.
///
/// EXAMPLES:
/// ```zig
/// var code: i32 = 0;
/// const db = sl.OpenSQLDatabase("RAM:notes.db", 0, &code) orelse return code;
/// defer sl.CloseSQLDatabase(db);
/// ```
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CloseSQLDatabase`, `SQLError`, `PrepareSQL`, `ExecuteSQL`
pub fn OpenSQLDatabase(base: *SQLiteBase, name: [*:0]const u8, flags: u32, code: ?*i32) ?*sqlite.Database {
    _ = base;
    const wanted: u32 = if (flags == 0) sqlite.SQLITE_OPEN_READWRITE | sqlite.SQLITE_OPEN_CREATE else flags & public_flags;
    const db = _database.make() orelse {
        if (code) |out| out.* = sqlite.SQLITE_NOMEM;
        return null;
    };
    const answer = _database.run(db, openOnStack, .{ db, name, wanted });
    if (code) |out| out.* = answer;
    if (answer != c.SQLITE_OK) {
        _database.unmake(db);
        return null;
    }
    return _database.handleOf(db);
}

/// The flags a caller may give.
const public_flags: u32 = sqlite.SQLITE_OPEN_READONLY | sqlite.SQLITE_OPEN_READWRITE | sqlite.SQLITE_OPEN_CREATE |
    sqlite.SQLITE_OPEN_URI | sqlite.SQLITE_OPEN_MEMORY | sqlite.SQLITE_OPEN_EXRESCODE;

fn openOnStack(db: *_database.Db, name: [*:0]const u8, flags: u32) c_int {
    var handle: ?*c.sqlite3 = null;
    const answer = c.sqlite3_open_v2(name, &handle, @bitCast(flags), null);
    if (answer != c.SQLITE_OK) {
        _ = c.sqlite3_close(handle);
        return answer;
    }
    db.handle = handle;
    return c.SQLITE_OK;
}
