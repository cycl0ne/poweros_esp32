// SPDX-License-Identifier: MIT
//! Search: the lines of files that hold a text, or the files whose names
//! match a pattern. Built against the SDK only.
//!
//!   Search FROM/M,SEARCH/A,ALL/S,NONUM/S,QUIET/S,QUICK/S,FILE/S,PATTERN/S,REGEXP/S
//!
//!   Search S: assign                     the lines of S:'s files that hold "assign"
//!   Search #?.zig fn ALL                 the same below the current directory too
//!   Search C: "(list|dir)" PATTERN       a pattern of dos's, anywhere in a line
//!   Search Docs: "^##+ \w" REGEXP        a regular expression
//!   Search SYS: #?.info FILE ALL         the files whose names match
//!   List | Search dir                    the lines of what is piped in
//!
//! SEARCH is found without care for case, as names are compared: by
//! Unicode's simple case folding. Alone it is a text, found anywhere in a
//! line. With PATTERN it is a pattern of dos's (`#?`, `(a|b)`, `[a-z]`,
//! `~x`), found anywhere in a line. With REGEXP it is a regular
//! expression in ECMAScript's syntax with its `u` flag, matched by
//! regexp.library, which Search opens only then: `^` and `$` are the
//! line's start and end, `\p{...}` names a property of Unicode's, and
//! `(?-i:...)` matches part of it with case. In quotes `*` is the
//! shell's escape: an expression's star is `**` there (`"^\s**fn "`), or
//! the expression is left without quotes where it holds no space. `*N`
//! is a newline, which a line has at each side for a text and a pattern:
//! `"*Nfn "` finds the lines that start with `fn `.
//!
//! FROM names files, directories and patterns; without it, everything in
//! the current directory - with SEARCH's keyword then, as a word alone
//! is taken for FROM: `Search SEARCH assign`. A directory FROM names is
//! searched; one a
//! pattern finds is searched with ALL, which goes into every directory
//! below.
//!
//! Each file's name is printed, indented by its depth, and under it its
//! lines that hold SEARCH, each after its number (NONUM leaves those
//! off); a single file named alone is not named. QUIET prints only the
//! names of the files that hold SEARCH, each with its full path. QUICK
//! prints each file's path over the last on one line, so that the search
//! can be followed, and keeps those that hold SEARCH. FILE matches
//! SEARCH against the names, not what the files hold - a pattern the
//! whole name must match, or a regular expression found in it - and
//! prints each that does with its path; QUIET and QUICK do nothing
//! there.
//!
//! With its input redirected - `<`, or a pipe - Search reads that
//! instead of files, with `SEARCH/A,PATTERN/S,NONUM/S,REGEXP/S`; NIL:,
//! the input of a command started in the background, is not read.
//!
//! A line longer than 1024 bytes is searched in pieces, each starting at
//! the last one's half, so that a text across their edge is found; a NUL
//! ends a line as a newline does, so that the texts in a program are
//! found too, and a carriage return before a newline is the line's end.
//! A control character is printed as a dot.
//!
//! Ctrl-C stops the search, Ctrl-D leaves the file being read for the
//! next. The return code is 0 when SEARCH was found, 5 when it was not,
//! and 20 on an error.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const regexp = sdk.regexp;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const RegExpBase = sdk.interface.regexp.RegExpBase;
const FileHandle = dos.FileHandle;
const rdargs = dos.rdargs;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "Search";
const VERSION_STRING = "\x00$VER: Search 1.0 (09.12.2026)\r\n";

const template = "FROM/M,SEARCH/A,ALL/S,NONUM/S,QUIET/S,QUICK/S,FILE/S,PATTERN/S,REGEXP/S";
const arg_from = 0;
const arg_search = 1;
const arg_all = 2;
const arg_nonum = 3;
const arg_quiet = 4;
const arg_quick = 5;
const arg_file = 6;
const arg_pattern = 7;
const arg_regexp = 8;

/// What reading redirected input takes.
const filter_template = "SEARCH/A,PATTERN/S,NONUM/S,REGEXP/S";

const MSG_ABANDONED = "** File abandoned\n";
const MSG_BOTH = "Can't specify both PATTERN and REGEXP\n";
const MSG_NO_REGEXP = "Search needs regexp.library for REGEXP\n";
const MSG_DIR = " (dir)\n";

/// What follows a file's name.
const After = enum {
    /// "..": the indented form, its lines below it.
    lines,
    /// The rest of the line cleared and back to its start: QUICK, the
    /// next name over it.
    over,
    /// A newline: a name with its path.
    newline,

    fn text(after: After) [*:0]const u8 {
        return switch (after) {
            .lines => "..\n",
            .over => "\x1b[K\r",
            .newline => "\n",
        };
    }
};

/// The bytes of a line searched at once.
const line_size = 1024;
/// What one Read asks for.
const block_size = 4096;
/// The spaces before a file's name in the indented form, and what each
/// directory deeper adds.
const first_indent = 3;
const indent_step = 5;

const Options = struct {
    from: []const [*:0]const u8 = &.{},
    search: [*:0]const u8 = "",
    all: bool = false,
    nonum: bool = false,
    quiet: bool = false,
    quick: bool = false,
    file: bool = false,
    pattern: bool = false,
    regexp: bool = false,
};

/// How the last piece of a line ended, which says where the next starts.
const Ending = enum {
    /// A newline: the next piece starts a line.
    newline,
    /// A NUL, or the end of the file.
    nul,
    /// The piece filled the buffer: the next goes on from its half.
    full,
    /// It filled the buffer and matched: the next goes on after it, as
    /// its half need not be searched again.
    full_matched,
};

const Run = struct {
    sys: *ExecBase,
    dl: *DosBase,
    ub: *UtilityBase,
    rb: ?*RegExpBase = null,
    re: ?*regexp.RegExp = null,
    options: Options = .{},
    /// SEARCH as utility.library's tokens, where it is no regular
    /// expression.
    tokens: [*:0]const u8 = "",
    /// SEARCH was found somewhere.
    found: bool = false,
    /// The indented form: a content search without QUICK or QUIET.
    indented: bool = false,
    /// A name QUICK printed is on the line, the cursor at its start.
    name_shown: bool = false,

    // The file being read.
    file: ?*FileHandle = null,
    block: [block_size]u8 = undefined,
    block_length: usize = 0,
    block_at: usize = 0,
    /// Read's error, which ends the file.
    read_error: i32 = 0,
    /// The newlines read so far.
    newlines: u64 = 0,
    ending: Ending = .newline,
    /// The piece being searched: a newline first where it starts a line,
    /// its bytes, a newline where one ended it, a NUL.
    text: [line_size + 3]u8 = undefined,
    /// Where the piece's bytes are in `text`, and how many.
    content_at: usize = 0,
    content_length: usize = 0,
    /// The number of the line the piece is of.
    line_number: u64 = 0,

    /// The directory's full path with a '/' or ':' after it, for the
    /// names printed with their paths; stale where it must be asked again.
    path: [dos.path_max + 2]u8 = undefined,
    path_stale: bool = true,
    anchor: dos.AnchorPath = .{},
};

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    const utility_lib = sys.OpenLibrary(sdk.interface.utility.NAME, 1) orelse {
        _ = dl.PrintFault(dos.ERROR_INVALID_RESIDENT_LIBRARY, COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(utility_lib);

    const block = sys.AllocVec(@sizeOf(Run), exec.MEMF_CLEAR) orelse {
        _ = dl.PrintFault(dos.ERROR_NO_FREE_STORE, COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(block);
    // Set field by field: the block is cleared, and the whole made at
    // once could be made on the stack first.
    const run: *Run = @ptrCast(@alignCast(block));
    run.sys = sys;
    run.dl = dl;
    run.ub = @ptrCast(utility_lib);
    run.rb = null;
    run.re = null;
    run.tokens = "";
    run.path_stale = true;
    run.ending = .newline;
    run.anchor = .{};

    const filtering = readsInput(dl);
    var argv: [9]usize = @splat(0);
    const rda = if (filtering)
        dl.ReadArgs(filter_template, &argv, null)
    else
        dl.ReadArgs(template, &argv, null);
    const read_args = rda orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(read_args);
    if (filtering) {
        run.options = .{
            .search = rdargs.string(argv[0]).?,
            .pattern = argv[1] != 0,
            .nonum = argv[2] != 0,
            .regexp = argv[3] != 0,
        };
    } else {
        run.options = .{
            .from = rdargs.multi(argv[arg_from]),
            .search = rdargs.string(argv[arg_search]).?,
            .all = argv[arg_all] != 0,
            .nonum = argv[arg_nonum] != 0,
            .quiet = argv[arg_quiet] != 0,
            .quick = argv[arg_quick] != 0,
            .file = argv[arg_file] != 0,
            .pattern = argv[arg_pattern] != 0,
            .regexp = argv[arg_regexp] != 0,
        };
    }
    const options = &run.options;
    if (options.pattern and options.regexp) {
        _ = dl.PutStr(MSG_BOTH);
        return dos.RETURN_FAIL;
    }
    if (options.file) {
        options.quick = false;
        options.quiet = false;
    }
    run.indented = !options.file and !options.quick and !options.quiet;

    // SEARCH made ready: compiled, or turned into tokens.
    var tokens_block: ?*anyopaque = null;
    defer if (tokens_block) |made| sys.FreeVec(made);
    if (options.regexp) {
        const regexp_lib = sys.OpenLibrary(regexp.REGEXPNAME, 1) orelse {
            _ = dl.PutStr(MSG_NO_REGEXP);
            return dos.RETURN_FAIL;
        };
        run.rb = @ptrCast(regexp_lib);
        var report = regexp.Error{};
        const search = options.search;
        run.re = run.rb.?.CompileRegExp(search, length(search), regexp.REGEXPF_IGNORECASE | regexp.REGEXPF_UNICODE, &report);
        if (run.re == null) {
            var why: [128]u8 = undefined;
            _ = run.rb.?.Fault(report.code, COMMAND_NAME, &why, why.len);
            _ = Printf(dl, "%s at byte %lu\n", .{ @as([*:0]const u8, @ptrCast(&why)), @as(u64, report.offset) });
            sys.CloseLibrary(regexp_lib);
            return dos.RETURN_FAIL;
        }
    } else {
        tokens_block = makeTokens(run) orelse return dos.RETURN_FAIL;
    }
    defer if (run.rb) |rb| {
        rb.FreeRegExp(run.re);
        sys.CloseLibrary(rb.lib());
    };

    var code: i32 = 0;
    if (filtering) {
        code = searchLines(run, dl.Input().?, null);
    } else {
        const everything = [_][*:0]const u8{"#?"};
        const from = if (options.from.len == 0) everything[0..] else options.from;
        for (from) |name| {
            code = searchFrom(run, name, from.len == 1 and options.from.len != 0);
            if (code != 0) {
                if (code != dos.ERROR_BREAK) _ = dl.PrintFault(code, name);
                break;
            }
        }
        // The name QUICK left of a file without SEARCH in it, cleared.
        if (run.name_shown) _ = dl.PutStr("\r\x1b[K");
    }
    if (code == dos.ERROR_BREAK) {
        _ = dl.PrintFault(code, null);
        return dos.RETURN_WARN;
    }
    if (code != 0) {
        if (filtering) _ = dl.PrintFault(code, COMMAND_NAME);
        return dos.RETURN_FAIL;
    }
    return if (run.found) dos.RETURN_OK else dos.RETURN_WARN;
}

/// Whether the input is what to search, not files: a file or a pipe -
/// `<`, `|`, a shell a pipe's stage runs in -, or a console that is not
/// the shell's own. NIL:, a background command's, holds nothing.
fn readsInput(dl: *DosBase) bool {
    const input = dl.Input() orelse return false;
    const own = if (dl.Cli()) |shell| shell.standard_input else null;
    if (dl.IsInteractive(input)) {
        if (input == own) return false;
        // Another handle on the shell's own console is that console.
        if (own) |console| if (dl.IsInteractive(console) and console.task == input.task) return false;
        return true;
    }
    const nil = dl.GetDeviceProc("NIL:", null) orelse return true;
    defer dl.FreeDeviceProc(nil);
    return nil.port != input.task;
}

fn length(string: [*:0]const u8) usize {
    var count: usize = 0;
    while (string[count] != 0) count += 1;
    return count;
}

/// SEARCH as the tokens utility.library matches with, in a block the
/// caller frees: the whole name for FILE, anywhere in the line for a
/// pattern (`#?(...)#?`), and a text with each of the pattern's own
/// characters quoted. Null, the fault printed, where it does not parse.
fn makeTokens(run: *Run) ?*anyopaque {
    const search = run.options.search;
    const search_length = length(search);
    // The source at most doubles, and folding a character may lengthen
    // it by half again.
    const source_size = 2 * search_length + 8;
    const tokens_size = 2 * source_size + 16;
    const block = run.sys.AllocVec(source_size + tokens_size, exec.MEMF_CLEAR) orelse {
        _ = run.dl.PrintFault(dos.ERROR_NO_FREE_STORE, COMMAND_NAME);
        return null;
    };
    const source: [*]u8 = @ptrCast(block);
    const tokens = source + source_size;
    var at: usize = 0;
    if (run.options.file) {
        @memcpy(source[0..search_length], search[0..search_length]);
        at = search_length;
    } else if (run.options.pattern) {
        for ("#?(") |char| put(source, &at, char);
        for (search[0..search_length]) |char| put(source, &at, char);
        for (")#?") |char| put(source, &at, char);
    } else {
        for ("#?") |char| put(source, &at, char);
        for (search[0..search_length]) |char| {
            if (isPatternChar(char)) put(source, &at, '\'');
            put(source, &at, char);
        }
        for ("#?") |char| put(source, &at, char);
    }
    source[at] = 0;
    if (run.ub.ParsePatternNoCase(@ptrCast(source), tokens, tokens_size) < 0) {
        _ = run.dl.PrintFault(run.dl.IoErr(), COMMAND_NAME);
        run.sys.FreeVec(block);
        return null;
    }
    run.tokens = @ptrCast(tokens);
    return block;
}

fn put(into: [*]u8, at: *usize, char: u8) void {
    into[at.*] = char;
    at.* += 1;
}

/// A character dos's patterns read as more than itself.
fn isPatternChar(char: u8) bool {
    return switch (char) {
        '*', '~', '[', ']', '#', '?', '(', ')', '|', '%', '\'' => true,
        else => false,
    };
}

/// Everything `name` matches, searched: its files, and the directories
/// it names or ALL goes into. 0, or why it stopped.
fn searchFrom(run: *Run, name: [*:0]const u8, alone: bool) i32 {
    const dl = run.dl;
    const options = &run.options;
    const ap = &run.anchor;
    ap.* = .{};
    ap.break_bits = exec.SIGBREAKF_CTRL_C;
    ap.flags = dos.APF_DOWILD;
    run.path_stale = true;
    var indent: isize = first_indent;
    var depth: usize = 0;

    var code = dl.MatchFirst(name, ap);
    // One file named alone is not named.
    const single = code == 0 and alone and !dos.isDirectory(ap.info.dir_entry_type) and ap.flags & dos.APF_ITSWILD == 0;
    while (code == 0) {
        const own: [*:0]const u8 = @ptrCast(&ap.info.file_name);
        if (!dos.isDirectory(ap.info.dir_entry_type)) {
            if (ap.flags & dos.APF_DirChanged != 0) run.path_stale = true;
            var take = true;
            if (options.file) {
                take = matchName(run, own);
                if (take) run.found = true;
            }
            if (take) {
                const after: After = if (run.indented) .lines else if (options.quick) .over else .newline;
                // Named now, unless QUIET waits for a line that holds
                // SEARCH, or the file was named alone.
                if ((!options.quiet or options.quick) and !single) printName(run, indent, own, after);
                if (!options.file) code = searchFile(run, own, indent);
            }
        } else if (ap.flags & dos.APF_DIDDIR != 0) {
            // Out of a directory again.
            if (run.indented) indent -= indent_step else run.path_stale = true;
            depth -= 1;
            ap.flags &= ~dos.APF_DIDDIR;
        } else {
            if (run.indented) {
                // A device's root has no name; its files are not indented
                // for it.
                if (own[0] != 0) {
                    spaces(dl, indent + 2);
                    _ = dl.PutStr(own);
                    _ = dl.PutStr(MSG_DIR);
                } else indent -= indent_step;
            }
            if (options.all or (depth == 0 and ap.flags & dos.APF_ITSWILD == 0)) {
                ap.flags |= dos.APF_DODIR;
                depth += 1;
                if (run.indented) indent += indent_step else run.path_stale = true;
            }
        }
        if (code == 0) code = dl.MatchNext(ap);
    }
    if (code == dos.ERROR_NO_MORE_ENTRIES) code = 0;
    dl.MatchEnd(ap);
    return code;
}

/// FILE: whether the name matches SEARCH.
fn matchName(run: *Run, name: [*:0]const u8) bool {
    if (run.re) |re| return run.rb.?.MatchRegExp(re, name, length(name), 0, null, 0) == 1;
    return run.ub.MatchPatternNoCase(run.tokens, name);
}

fn spaces(dl: *DosBase, count: isize) void {
    const blanks = "                ";
    var left: usize = @intCast(@max(count, 0));
    while (left > 0) {
        const now = @min(left, blanks.len);
        _ = dl.WriteChars(blanks, @intCast(now));
        left -= now;
    }
}

/// A file's name: indented, or after its directory's full path.
fn printName(run: *Run, indent: isize, name: [*:0]const u8, after: After) void {
    const dl = run.dl;
    if (run.indented) {
        spaces(dl, indent);
    } else {
        if (run.path_stale) {
            run.path_stale = false;
            run.path[0] = 0;
            const directory = if (run.anchor.last) |level| level.lock else null;
            if (dl.NameFromLock(directory, &run.path, dos.path_max)) {
                const path_length = length(@ptrCast(&run.path));
                if (path_length > 0 and run.path[path_length - 1] != ':') {
                    run.path[path_length] = '/';
                    run.path[path_length + 1] = 0;
                }
            }
        }
        _ = dl.PutStr(@ptrCast(&run.path));
    }
    _ = dl.PutStr(name);
    _ = dl.PutStr(after.text());
    run.name_shown = after == .over;
}

/// The file the anchor is at, opened in its directory and searched.
fn searchFile(run: *Run, name: [*:0]const u8, indent: isize) i32 {
    const dl = run.dl;
    const old = dl.CurrentDir(if (run.anchor.last) |level| level.lock else null);
    const opened = dl.Open(name, dos.MODE_OLDFILE);
    _ = dl.CurrentDir(old);
    const file = opened orelse {
        _ = dl.PrintFault(dl.IoErr(), name);
        return 0;
    };
    defer _ = dl.Close(file);
    const code = searchLines(run, file, .{ .name = name, .indent = indent });
    if (code != 0 and code != dos.ERROR_BREAK) {
        _ = dl.PrintFault(code, name);
        return 0;
    }
    return code;
}

/// The file a line of which QUIET names.
const Named = struct { name: [*:0]const u8, indent: isize };

/// Every line of `file` that holds SEARCH printed - or, for QUIET, the
/// file named at the first. 0, or why it stopped.
fn searchLines(run: *Run, file: *FileHandle, named: ?Named) i32 {
    const dl = run.dl;
    run.file = file;
    run.block_length = 0;
    run.block_at = 0;
    run.read_error = 0;
    run.newlines = 0;
    run.ending = .newline;
    while (nextPiece(run)) {
        const answer = matchPiece(run);
        if (answer < 0) return if (answer == -regexp.REGEXPERR_BREAK) dos.ERROR_BREAK else dos.ERROR_NO_FREE_STORE;
        if (answer == 1) {
            run.found = true;
            if (run.ending == .full) run.ending = .full_matched;
            if (run.options.quiet) {
                if (named) |which| {
                    // QUICK has the name on the line already: kept there.
                    if (run.name_shown) {
                        _ = dl.PutStr("\n");
                        run.name_shown = false;
                    } else printName(run, which.indent, which.name, .newline);
                }
                break;
            }
            if (run.name_shown) {
                _ = dl.PutStr("\n");
                run.name_shown = false;
            }
            printPiece(run);
        }
        const signals = dl.CheckSignal(exec.SIGBREAKF_CTRL_C | exec.SIGBREAKF_CTRL_D);
        if (signals & exec.SIGBREAKF_CTRL_C != 0) return dos.ERROR_BREAK;
        if (signals & exec.SIGBREAKF_CTRL_D != 0) {
            _ = dl.PutStr(MSG_ABANDONED);
            return 0;
        }
    }
    return run.read_error;
}

/// The next byte of the file; null at its end or on an error.
fn nextByte(run: *Run) ?u8 {
    if (run.block_at == run.block_length) {
        const got = run.dl.Read(run.file, &run.block, run.block.len);
        if (got <= 0) {
            if (got < 0) run.read_error = run.dl.IoErr();
            return null;
        }
        run.block_length = @intCast(got);
        run.block_at = 0;
    }
    const byte = run.block[run.block_at];
    run.block_at += 1;
    return byte;
}

/// The next piece of a line into `text`; false at the file's end.
fn nextPiece(run: *Run) bool {
    const text = &run.text;
    var at: usize = 0;
    switch (run.ending) {
        .newline => {
            text[0] = '\n';
            at = 1;
            run.line_number = run.newlines + 1;
        },
        .nul => run.line_number = run.newlines + 1,
        .full_matched => {},
        .full => {
            // The last piece's second half again, from a character's
            // first byte.
            var half = run.content_length / 2;
            while (half > 0 and run.text[run.content_at + half] & 0xC0 == 0x80) half -= 1;
            const kept = run.content_length - half;
            const from = run.content_at + half;
            var index: usize = 0;
            while (index < kept) : (index += 1) text[index] = text[from + index];
            at = kept;
        },
    }
    run.content_at = if (run.ending == .newline) 1 else 0;
    var byte = nextByte(run) orelse return false;
    var ending: Ending = .full;
    while (true) {
        if (byte == '\n') {
            ending = .newline;
            break;
        }
        if (byte == 0) {
            ending = .nul;
            break;
        }
        text[at] = byte;
        at += 1;
        if (at - run.content_at == line_size) break;
        byte = nextByte(run) orelse {
            ending = .nul;
            break;
        };
    }
    run.content_length = at - run.content_at;
    if (ending == .newline) {
        run.newlines += 1;
        // A carriage return before the newline is the line's end too.
        if (run.content_length > 0 and text[at - 1] == '\r') {
            run.content_length -= 1;
            at -= 1;
        }
        text[at] = '\n';
        at += 1;
    }
    text[at] = 0;
    run.ending = ending;
    return true;
}

/// 1 when the piece holds SEARCH, 0 when not, a negative REGEXPERR_*
/// when matching failed.
fn matchPiece(run: *Run) i32 {
    if (run.re) |re| {
        const content = run.text[run.content_at..][0..run.content_length];
        return run.rb.?.MatchRegExp(re, content.ptr, content.len, 0, null, 0);
    }
    return @intFromBool(run.ub.MatchPatternNoCase(run.tokens, @ptrCast(&run.text)));
}

/// The piece as a line of output: its number, its bytes with a dot for
/// each control character but a tab, a newline.
fn printPiece(run: *Run) void {
    const dl = run.dl;
    if (!run.options.nonum) _ = Printf(dl, "%6lu ", .{run.line_number});
    const content = run.text[run.content_at..][0..run.content_length];
    var from: usize = 0;
    for (content, 0..) |byte, index| {
        if ((byte < 0x20 and byte != '\t') or byte == 0x7F) {
            if (index > from) _ = dl.WriteChars(content[from..].ptr, @intCast(index - from));
            _ = dl.WriteChars(".", 1);
            from = index + 1;
        }
    }
    if (content.len > from) _ = dl.WriteChars(content[from..].ptr, @intCast(content.len - from));
    _ = dl.PutStr("\n");
}

export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
