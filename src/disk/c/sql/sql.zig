// SPDX-License-Identifier: MIT
//! SQL: SQL run on an SQLite database through sqlite.library, a statement
//! from the command line or as many as are typed or read from the input.
//!
//!   SQL DATABASE/A,STATEMENT/F,CSV/S,COLUMNS/S,HEADER/S,READONLY/S
//!
//!   SQL RAM:notes.db "CREATE TABLE notes(day, text)"
//!   SQL RAM:notes.db SELECT * FROM notes WHERE day > 3
//!   SQL RAM:notes.db                     a prompt, a statement a line
//!   SQL RAM:notes.db <Work:make.sql      every statement of a file
//!
//! The database is made when it is not there, unless READONLY, which
//! opens one that is to be read alone. With STATEMENT - everything after
//! the name, as it stands - that text is run, and SQL ends. Without it,
//! SQL reads its input: at a console under the prompt `SQL> ` (`...> `
//! while a statement goes on), a statement run once a line ends in `;`.
//! A line of its own beginning with `.` is said to SQL itself:
//! `.quit`, `.mode list|csv|columns`, `.headers on|off`, `.tables` and
//! `.schema`.
//!
//! **Rows** are written as a list, each column's value as SQLite writes
//! it as text and `|` between them; CSV writes them as RFC 4180 has it,
//! COLUMNS in columns as wide as the names and the first row's values,
//! the names above them. HEADER writes the names above a list or CSV.
//! NULL is written as nothing.
//!
//! Ctrl-C stops the statement running, at its next row. SQL ends with 0
//! when every statement ran, 5 when Ctrl-C stopped it, 10 when a
//! statement failed - what failed is written to the error output, and
//! SQL goes on with the next - and 20 when it could not start.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const sqlite = sdk.sqlite;
const utility = sdk.utility;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const SQLiteBase = sdk.interface.sqlite.SQLiteBase;
const Printf = dos.stdio.Printf;
const FPrintf = dos.stdio.FPrintf;

pub const COMMAND_NAME = "SQL";
const VERSION_STRING = "\x00$VER: SQL 1.0 (15.12.2026)\r\n";

const template = "DATABASE/A,STATEMENT/F,CSV/S,COLUMNS/S,HEADER/S,READONLY/S";
const arg_database = 0;
const arg_statement = 1;
const arg_csv = 2;
const arg_columns = 3;
const arg_header = 4;
const arg_readonly = 5;

const MSG_NOLIBRARY = "%s: cannot open %s version 1\n";
const MSG_NOOPEN = "%s: cannot open %s: %s\n";
const MSG_FAILED = "%s: %s\n";
const MSG_NOMEMORY = "%s: no memory\n";
const MSG_DOT = "%s: no such command %s - .quit, .mode list|csv|columns, .headers on|off, .tables, .schema\n";

/// The widest a column is written in COLUMNS.
const column_max = 64;
/// The most columns COLUMNS sets out; more are written after them as a
/// list is.
const columns_max = 64;

const Mode = enum { list, csv, columns };

const Run = struct {
    sys: *ExecBase,
    dl: *DosBase,
    sl: *SQLiteBase,
    db: *sqlite.Database,
    out: ?*dos.FileHandle,
    mode: Mode,
    header: bool,
    /// Rows of the statement running so far.
    rows: u32 = 0,
    widths: [columns_max]u32 = @splat(0),
    broken: bool = false,
    failed: bool = false,
};

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);

    var argv: [6]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);

    const sqlite_lib = sys.OpenLibrary(sqlite.SQLITENAME, 1) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, sqlite.SQLITENAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(sqlite_lib);
    const sl: *SQLiteBase = @ptrCast(sqlite_lib);

    const name: [*:0]const u8 = @ptrFromInt(argv[arg_database]);
    const flags: u32 = if (argv[arg_readonly] != 0) sqlite.SQLITE_OPEN_READONLY else 0;
    var code: i32 = 0;
    const db = sl.OpenSQLDatabase(name, flags, &code) orelse {
        _ = FPrintf(dl, dl.ErrorOutput(), MSG_NOOPEN, .{ COMMAND_NAME, name, describe(code) });
        return dos.RETURN_FAIL;
    };
    defer sl.CloseSQLDatabase(db);

    var run: Run = .{
        .sys = sys,
        .dl = dl,
        .sl = sl,
        .db = db,
        .out = dl.Output(),
        .mode = if (argv[arg_columns] != 0) .columns else if (argv[arg_csv] != 0) .csv else .list,
        .header = argv[arg_header] != 0,
    };
    if (argv[arg_statement] != 0) {
        execute(&run, @ptrFromInt(argv[arg_statement]));
    } else {
        readInput(&run);
    }
    _ = dl.Flush(run.out);
    if (run.broken) return dos.RETURN_WARN;
    if (run.failed) return dos.RETURN_ERROR;
    return dos.RETURN_OK;
}

/// What a code of OpenSQLDatabase's means, in a few words.
fn describe(code: i32) [*:0]const u8 {
    return switch (code & sqlite.SQLITE_PRIMARY_MASK) {
        sqlite.SQLITE_CANTOPEN => "the file cannot be opened",
        sqlite.SQLITE_NOMEM => "no memory",
        sqlite.SQLITE_PERM => "not allowed",
        sqlite.SQLITE_MISUSE => "the flags are wrong",
        else => "SQLite failed",
    };
}

/// Every statement of `text` run, its rows written.
fn execute(run: *Run, text: [*:0]const u8) void {
    var hook: utility.Hook = .{ .entry = &row, .data = run };
    run.rows = 0;
    const answer = run.sl.ExecuteSQL(run.db, text, &hook);
    if (answer == sqlite.SQLITE_OK) return;
    if (answer == sqlite.SQLITE_ABORT and run.broken) {
        _ = FPrintf(run.dl, run.out, "***Break\n", .{});
        return;
    }
    var message: ?[*:0]const u8 = null;
    _ = run.sl.SQLError(run.db, &message);
    _ = FPrintf(run.dl, run.dl.ErrorOutput(), MSG_FAILED, .{ COMMAND_NAME, message orelse "failed" });
    run.failed = true;
}

/// A row of the statement running, written out; nonzero at Ctrl-C.
fn row(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    _ = message;
    const run: *Run = @ptrCast(@alignCast(hook.data.?));
    const statement: *sqlite.Statement = @ptrCast(object.?);
    if (run.dl.CheckSignal(exec.SIGBREAKF_CTRL_C) != 0) {
        run.broken = true;
        return 1;
    }
    const sl = run.sl;
    const count: u32 = @intCast(@max(sl.CountSQLColumns(statement), 0));
    if (run.rows == 0) heading(run, statement, count);
    run.rows += 1;
    var column: u32 = 0;
    while (column < count) : (column += 1) {
        if (column != 0) separate(run);
        var length: i32 = 0;
        const text = sl.GetSQLText(statement, @intCast(column), &length);
        const bytes: []const u8 = if (text) |t| t[0..@intCast(length)] else "";
        value(run, column, bytes, column + 1 == count);
    }
    putc(run, '\n');
    return 0;
}

/// What goes above a statement's rows: the names, in COLUMNS with a line
/// of dashes under them, as wide as the first row's values.
fn heading(run: *Run, statement: *sqlite.Statement, count: u32) void {
    const sl = run.sl;
    if (run.mode == .columns) {
        var column: u32 = 0;
        while (column < count and column < columns_max) : (column += 1) {
            var length: i32 = 0;
            _ = sl.GetSQLText(statement, @intCast(column), &length);
            const name_length: u32 = @intCast(std.mem.len(sl.GetSQLColumnName(statement, @intCast(column)) orelse ""));
            run.widths[column] = @min(@max(name_length, @as(u32, @intCast(length)), 1), column_max);
        }
    } else if (!run.header) return;
    var column: u32 = 0;
    while (column < count) : (column += 1) {
        if (column != 0) separate(run);
        const name = sl.GetSQLColumnName(statement, @intCast(column)) orelse "";
        value(run, column, std.mem.span(name), column + 1 == count);
    }
    putc(run, '\n');
    if (run.mode != .columns) return;
    column = 0;
    while (column < count) : (column += 1) {
        if (column != 0) separate(run);
        var dashes: u32 = if (column < columns_max) run.widths[column] else 1;
        while (dashes > 0) : (dashes -= 1) putc(run, '-');
    }
    putc(run, '\n');
}

fn separate(run: *Run) void {
    switch (run.mode) {
        .list => putc(run, '|'),
        .csv => putc(run, ','),
        .columns => _ = run.dl.FPuts(run.out, "  "),
    }
}

/// One value, as the mode writes it.
fn value(run: *Run, column: u32, bytes: []const u8, last: bool) void {
    switch (run.mode) {
        .list => write(run, bytes),
        .csv => {
            const quoted = for (bytes) |byte| {
                if (byte == ',' or byte == '"' or byte == '\n' or byte == '\r') break true;
            } else false;
            if (!quoted) return write(run, bytes);
            putc(run, '"');
            var start: usize = 0;
            for (bytes, 0..) |byte, at| {
                if (byte != '"') continue;
                write(run, bytes[start .. at + 1]);
                putc(run, '"');
                start = at + 1;
            }
            write(run, bytes[start..]);
            putc(run, '"');
        },
        .columns => {
            write(run, bytes);
            if (last or column >= columns_max) return;
            var pad: usize = run.widths[column] -| utf8Width(bytes);
            while (pad > 0) : (pad -= 1) putc(run, ' ');
        },
    }
}

/// How many characters UTF-8 bytes are.
fn utf8Width(bytes: []const u8) u32 {
    var count: u32 = 0;
    for (bytes) |byte| {
        if (byte & 0xC0 != 0x80) count += 1;
    }
    return count;
}

fn write(run: *Run, bytes: []const u8) void {
    if (bytes.len != 0) _ = run.dl.FWrite(run.out, bytes.ptr, @intCast(bytes.len));
}

fn putc(run: *Run, byte: u8) void {
    _ = run.dl.FPutC(run.out, byte);
}

// --- reading statements -----------------------------------------------------------

/// A statement being gathered from its lines, in a block that grows.
const Gathered = struct {
    sys: *ExecBase,
    block: ?[*]u8 = null,
    size: usize = 0,
    used: usize = 0,

    fn append(g: *Gathered, bytes: []const u8) bool {
        if (g.used + bytes.len + 1 > g.size) {
            const wanted = @max(g.size * 2, g.used + bytes.len + 1, 4096);
            const grown: [*]u8 = @ptrCast(g.sys.AllocVec(wanted, exec.MEMF_ANY) orelse return false);
            if (g.block) |old| {
                @memcpy(grown[0..g.used], old[0..g.used]);
                g.sys.FreeVec(old);
            }
            g.block = grown;
            g.size = wanted;
        }
        @memcpy(g.block.?[g.used .. g.used + bytes.len], bytes);
        g.used += bytes.len;
        g.block.?[g.used] = 0;
        return true;
    }

    fn text(g: *Gathered) [*:0]const u8 {
        return @ptrCast(g.block.?);
    }

    fn free(g: *Gathered) void {
        if (g.block) |old| g.sys.FreeVec(old);
        g.* = .{ .sys = g.sys };
    }
};

/// The statements of the input, each run once the line it ends on is
/// read.
fn readInput(run: *Run) void {
    const dl = run.dl;
    const input = dl.Input();
    const prompting = dl.IsInteractive(input);
    var gathered: Gathered = .{ .sys = run.sys };
    defer gathered.free();
    var line: [4096]u8 = undefined;
    while (true) {
        if (prompting) {
            _ = dl.FPuts(run.out, if (gathered.used == 0) "SQL> " else "...> ");
            _ = dl.Flush(run.out);
        }
        const got = dl.FGets(input, &line, line.len) orelse break;
        const text = std.mem.sliceTo(@as([*:0]const u8, @ptrCast(got)), 0);
        const trimmed = std.mem.trim(u8, text, " \t\r\n");
        if (gathered.used == 0 and trimmed.len == 0) continue;
        if (gathered.used == 0 and trimmed[0] == '.') {
            if (!dot(run, trimmed)) break;
            _ = dl.Flush(run.out);
            continue;
        }
        if (!gathered.append(text)) {
            _ = FPrintf(dl, dl.ErrorOutput(), MSG_NOMEMORY, .{COMMAND_NAME});
            run.failed = true;
            gathered.free();
            continue;
        }
        if (trimmed.len == 0 or trimmed[trimmed.len - 1] != ';') continue;
        run.broken = false;
        execute(run, gathered.text());
        _ = dl.Flush(run.out);
        gathered.used = 0;
    }
    // A last statement without its `;`.
    if (gathered.used != 0) execute(run, gathered.text());
}

/// A line beginning with `.`, done; false for `.quit`.
fn dot(run: *Run, line: []const u8) bool {
    var words = std.mem.tokenizeAny(u8, line, " \t");
    const command = words.next() orelse return true;
    const argument = words.next() orelse "";
    if (std.mem.eql(u8, command, ".quit") or std.mem.eql(u8, command, ".exit")) return false;
    if (std.mem.eql(u8, command, ".mode")) {
        if (std.mem.eql(u8, argument, "list")) run.mode = .list else if (std.mem.eql(u8, argument, "csv")) run.mode = .csv else if (std.mem.eql(u8, argument, "columns") or std.mem.eql(u8, argument, "column")) run.mode = .columns else complain(run, line);
    } else if (std.mem.eql(u8, command, ".headers")) {
        run.header = std.mem.eql(u8, argument, "on");
    } else if (std.mem.eql(u8, command, ".tables")) {
        execute(run, "SELECT name FROM sqlite_schema WHERE type IN ('table','view') AND name NOT LIKE 'sqlite_%' ORDER BY name;");
    } else if (std.mem.eql(u8, command, ".schema")) {
        const mode = run.mode;
        const header = run.header;
        run.mode = .list;
        run.header = false;
        execute(run, "SELECT sql || ';' FROM sqlite_schema WHERE sql IS NOT NULL ORDER BY rowid;");
        run.mode = mode;
        run.header = header;
    } else complain(run, line);
    return true;
}

fn complain(run: *Run, line: []const u8) void {
    var copy: [64:0]u8 = @splat(0);
    const n = @min(line.len, copy.len);
    @memcpy(copy[0..n], line[0..n]);
    _ = FPrintf(run.dl, run.dl.ErrorOutput(), MSG_DOT, .{ COMMAND_NAME, @as([*:0]const u8, &copy) });
}

/// The "$VER:" string, which `Version <file>` looks for.
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
