// SPDX-License-Identifier: MIT
//! ExecuteSQL: runs every statement of a text, a hook called with each row.

const sdk = @import("sdk");
const utility = sdk.utility;
const sqlite = sdk.sqlite;
const SQLiteBase = @import("../sqlite_base.zig").SQLiteBase;
const _database = @import("../_database.zig");
const c = @import("../_c.zig");

/// Runs every statement of a text, a hook called with each row.
///
/// SYNOPSIS:
/// ```zig
/// fn ExecuteSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*:0]const u8, hook: ?*utility.Hook) i32
/// ```
///
/// SINCE: 1.0. LVO -120.
///
/// INPUTS:
/// - `database`: the database.
/// - `text`: SQL, any number of statements, `;` between them.
/// - `hook`: called for each row a statement answers, with the statement
///   as its object and no message; null when the rows are not wanted.
///
/// RESULT:
/// `SQLITE_OK` when every statement ran to its end. Otherwise the first
/// failure, the statements after it not run - its text in `SQLError` -,
/// `SQLITE_ABORT` when the hook answered nonzero, and `SQLITE_MISUSE` for
/// a null database.
///
/// BEHAVIOR:
/// What `sqlite3_exec` does, the hook given the statement rather than
/// the row as text: it reads the columns with the `GetSQL...` calls,
/// `CountSQLColumns` and `GetSQLColumnName`, as of a statement of its
/// own, and answers 0 to go on. A statement is compiled, run to its end
/// and given back before the next is compiled, so one may change what
/// the next one finds - `CREATE TABLE`, then `INSERT` into it.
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
/// The statement the hook gets is the library's, for the call: not to be
/// kept, disposed of, reset or stepped.
///
/// EXAMPLES:
/// ```zig
/// fn row(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
///     _ = message;
///     const sl: *SQLiteBase = @ptrCast(@alignCast(hook.data.?));
///     const name = sl.GetSQLText(@ptrCast(object), 0, null) orelse "";
///     ...
///     return 0;
/// }
/// var hook: utility.Hook = .{ .entry = &row, .data = sl };
/// _ = sl.ExecuteSQL(db, "CREATE TABLE t(name); INSERT INTO t VALUES ('one'); SELECT name FROM t;", &hook);
/// ```
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `PrepareSQL`, `StepSQL`, `SQLError`
pub fn ExecuteSQL(base: *SQLiteBase, database: ?*sqlite.Database, text: [*:0]const u8, hook: ?*utility.Hook) i32 {
    _ = base;
    const db = _database.dbOf(database) orelse return sqlite.SQLITE_MISUSE;
    return _database.run(db, executeOnStack, .{ db, text, hook });
}

fn executeOnStack(db: *_database.Db, text: [*:0]const u8, hook: ?*utility.Hook) i32 {
    var rest: [*:0]const u8 = text;
    while (rest[0] != 0) {
        var handle: ?*c.sqlite3_stmt = null;
        var tail: ?[*]const u8 = null;
        const answer = c.sqlite3_prepare_v2(db.handle, rest, -1, &handle, &tail);
        if (answer != c.SQLITE_OK) return answer;
        rest = @ptrCast(tail orelse return c.SQLITE_OK);
        const made = handle orelse continue;
        var stmt: _database.Stmt = .{ .handle = made, .db = db };
        while (true) {
            const step = c.sqlite3_step(made);
            if (step == c.SQLITE_ROW) {
                const entry = (hook orelse continue).entry orelse continue;
                if (entry(hook.?, _database.statementOf(&stmt), null) != 0) {
                    _ = c.sqlite3_finalize(made);
                    return c.SQLITE_ABORT;
                }
                continue;
            }
            _ = c.sqlite3_finalize(made);
            if (step != c.SQLITE_DONE) return step;
            break;
        }
    }
    return c.SQLITE_OK;
}
