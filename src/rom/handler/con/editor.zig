// SPDX-License-Identifier: MPL-2.0
//! The console handler's line editor and input queue, without devices:
//! it takes the terminal's bytes (`key`) and the program's output
//! (`write`), and answers READs (`read`); what goes to the terminal (echo,
//! redraws, output) goes to its sink.
//!
//! Cooked mode is line editing on a serial terminal: ^A/^Z start/end of line, ^X kill the line, ^B the same and
//! the history scan reset, ^K kill to the end (into the kill buffer), ^Y
//! yank, ^U delete to the start, ^W delete a word, BS delete left, ^R
//! history search (the text before the cursor as a prefix, any case), Tab
//! completes a name (below), CR ends a line, ^S holds what programs write until the next character
//! comes in (which is all ^Q is), Ctrl-\ ends the input; the terminal's
//! ESC [ sequences: arrows, Home/End, Delete, and the arrows with shift -
//! up the search, down an empty line below the newest of the history (as
//! ^B), left and right the start and the end of the line.
//!
//! **The line is UTF-8.** A byte past 0x7F is part of a character, which
//! goes into the line when it is whole; bytes that are no UTF-8 go in as
//! they came. The cursor, deleting and the history search go a character
//! at a time - a character together with the marks of no width written on
//! it - and the terminal's cursor is moved by the cells the characters
//! take (unicode.library's `CharWidth`). The search and the completion match in any
//! case by Unicode's simple case folding.
//! History is a 2 KiB ring of lines, a line equal to the newest isn't
//! added. Ctrl-C to Ctrl-F become break signals (swallowed in cooked mode,
//! passed on in raw mode). A READ gets one line at most; the rest of it
//! stays for the next READ. Raw mode: every byte goes to the reader at
//! once, without echo or editing, and there is no hold - ^S is a byte like
//! another there.
//!
//! **Tab** completes the word before the cursor - after the last space or
//! `=`, or after the quote that opens it - from the names in its
//! directory, the part of it up to its last `/` or `:` (none: the current
//! one). The names come from a `Completer`, the handler's to find; here
//! they are matched in any case and kept for a list (`Matches`). One name:
//! the word becomes it, with a `/` after a directory to go on into and a
//! space after a file. Several: the word goes as far as they all agree;
//! when that is no further a beep, and a second Tab lists them, sorted, in
//! columns under the line, with the prompt and the line again below. A
//! name with a space in it gets the word a quote in front, and a file's a
//! quote after it. Nothing found, or no directory: a beep.
//!
//! **Text can also be handed to a console from elsewhere** (`pushIn`), to
//! go in as though it were typed: `nextPushed` gives it out a character at
//! a time, and only while there is room for one, so a line that fills up
//! makes the rest of it wait rather than lose it. A break throws away what
//! is left of it.
//!
//! LF ends a line too (CR LF counts once), and 0x7F deletes left like BS
//! (terminals send it for Backspace; Delete is ESC [ 3 ~); other control
//! characters are dropped; output while a line is typed goes out on a line
//! of its own and the typed line is redrawn after it, so the writer never
//! waits for the line to be done; a raw READ doesn't stop at a LF; output
//! LF becomes CR LF in cooked mode, as a serial terminal needs.

const std = @import("std");
const exec = @import("sdk").exec;
const dos = @import("sdk").dos;
const utf8 = @import("sdk").utility.utf8;
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;

/// The longest line (with room for its LF): a command with two whole
/// paths in it, which is what a Copy or a Rename of two long names is.
pub const max_line = 2 * dos.path_max;
/// Lines that are done and waiting to be read. It holds a whole line and
/// then some, or a line could never be finished.
const ready_size = max_line + 512;
/// Text pushed into the input from elsewhere, waiting to be typed in.
/// A whole line and then some, so that a line's worth can be pushed at
/// once and what will not fit waits rather than being thrown away.
const pushed_size = max_line + 512;
/// The most of a prompt that is put back after other output interrupts it.
const prompt_max = 128;
const history_size = 2048;
/// What a Tab's matches keep for a list: the names, each ended by a 0, and
/// how many. Past either, the rest are counted and not shown.
const names_size = 2048;
const names_kept = 128;

const ESC = 0x1B;
const BEL = 0x07;

/// How many cells of the terminal `text` takes.
fn cellsOf(unicode_base: *UnicodeBase, text: []const u8) usize {
    var cells: usize = 0;
    var at: usize = 0;
    while (at < text.len) cells += unicode_base.CharWidth(utf8.next(text, &at));
    return cells;
}

/// How many characters `text` holds.
fn charsOf(text: []const u8) usize {
    var chars: usize = 0;
    var at: usize = 0;
    while (at < text.len) : (chars += 1) _ = utf8.next(text, &at);
    return chars;
}

/// Where the character before `at` in `text` starts, the marks of no
/// width written on it included: where a step left lands.
fn stepBack(unicode_base: *UnicodeBase, text: []const u8, at: usize) usize {
    var start = at;
    while (start > 0) {
        const found = utf8.readLast(text[0..start]);
        start -= found.length;
        if (unicode_base.CharWidth(found.char) != 0) break;
    }
    return start;
}

/// Where the character at `at` in `text` ends, the marks of no width
/// after it included: where a step right lands.
fn stepOver(unicode_base: *UnicodeBase, text: []const u8, at: usize) usize {
    if (at >= text.len) return at;
    var end = at + utf8.read(text[at..]).length;
    while (end < text.len) {
        const found = utf8.read(text[end..]);
        if (unicode_base.CharWidth(found.char) != 0) break;
        end += found.length;
    }
    return end;
}

/// How many bytes of `text` match `prefix` character by character in any
/// case; null when `text` does not start with it.
fn foldedPrefix(unicode_base: *UnicodeBase, text: []const u8, prefix: []const u8) ?usize {
    var in_text: usize = 0;
    var in_prefix: usize = 0;
    while (in_prefix < prefix.len) {
        if (in_text >= text.len) return null;
        const one = utf8.read(text[in_text..]);
        const other = utf8.read(prefix[in_prefix..]);
        if (unicode_base.FoldChar(one.char) != unicode_base.FoldChar(other.char)) return null;
        in_text += one.length;
        in_prefix += other.length;
    }
    return in_text;
}

/// Where the terminal's bytes go.
pub const Sink = struct {
    ctx: *anyopaque,
    write: *const fn (ctx: *anyopaque, bytes: []const u8) void,
};

/// The history: lines in a ring of bytes, each ended by a 0, the oldest
/// dropped for room.
pub const History = struct {
    buf: [history_size]u8 = undefined,
    used: usize = 0,

    /// The n-th newest line (0: the newest), or null.
    pub fn entry(h: *const History, n: usize) ?[]const u8 {
        var end = h.used;
        var i: usize = 0;
        while (end > 0) : (i += 1) {
            const zero = end - 1;
            var start = zero;
            while (start > 0 and h.buf[start - 1] != 0) start -= 1;
            if (i == n) return h.buf[start..zero];
            end = start;
        }
        return null;
    }

    pub fn add(h: *History, line: []const u8) void {
        if (line.len == 0 or line.len + 1 > history_size) return;
        if (h.entry(0)) |newest| {
            if (std.mem.eql(u8, newest, line)) return;
        }
        while (h.used + line.len + 1 > history_size) {
            const first = std.mem.indexOfScalar(u8, h.buf[0..h.used], 0).? + 1;
            std.mem.copyForwards(u8, h.buf[0 .. h.used - first], h.buf[first..h.used]);
            h.used -= first;
        }
        @memcpy(h.buf[h.used..][0..line.len], line);
        h.used += line.len;
        h.buf[h.used] = 0;
        h.used += 1;
    }
};

/// Where the names a Tab completes from come from: the handler's, which
/// knows where the program reading looks.
pub const Completer = struct {
    ctx: *anyopaque,
    /// Every entry of `dir` - the word up to its last `/` or `:`, empty for
    /// the current directory - given to `matches.add`. False when it is no
    /// directory, or cannot be read now.
    list: *const fn (ctx: *anyopaque, dir: []const u8, matches: *Matches) bool,
    /// How many characters wide the terminal is, for a list of names.
    columns: *const fn (ctx: *anyopaque) usize,
};

/// The names a Tab found for the word: how many start with what was
/// typed, what they all share, and the first of them for a list.
pub const Matches = struct {
    /// unicode.library, by which names are matched in any case; set by
    /// `reset`.
    unicode_base: *UnicodeBase = undefined,
    /// What a name has to start with, in any case: the word after its
    /// directory.
    start: []const u8 = "",
    count: usize = 0,
    /// The first name that matched, cut to what every one shares in any
    /// case; and whether it is a directory.
    common: [dos.name_max]u8 = undefined,
    common_len: usize = 0,
    dir: bool = false,
    /// The names kept for a list, each with a `/` after a directory's and
    /// a 0 at its end, and where each starts.
    names: [names_size]u8 = undefined,
    names_len: usize = 0,
    starts: [names_kept]u16 = undefined,
    kept: usize = 0,

    /// Empty, for names that start with `start`, matched in any case by
    /// `unicode_base`.
    pub fn reset(m: *Matches, unicode_base: *UnicodeBase, start: []const u8) void {
        m.unicode_base = unicode_base;
        m.start = start;
        m.count = 0;
        m.common_len = 0;
        m.dir = false;
        m.names_len = 0;
        m.kept = 0;
    }

    /// A name in the directory: counted, and kept while there is room,
    /// when it starts with `start`.
    pub fn add(m: *Matches, name: []const u8, is_dir: bool) void {
        if (name.len > m.common.len or foldedPrefix(m.unicode_base, name, m.start) == null) return;
        if (m.count == 0) {
            @memcpy(m.common[0..name.len], name);
            m.common_len = name.len;
            m.dir = is_dir;
        } else {
            // As many whole characters as the two share in any case.
            var shared: usize = 0;
            var in_name: usize = 0;
            while (shared < m.common_len and in_name < name.len) {
                const one = utf8.read(m.common[shared..m.common_len]);
                const other = utf8.read(name[in_name..]);
                if (m.unicode_base.FoldChar(one.char) != m.unicode_base.FoldChar(other.char)) break;
                shared += one.length;
                in_name += other.length;
            }
            m.common_len = shared;
        }
        m.count += 1;
        const size = name.len + @intFromBool(is_dir) + 1;
        if (m.kept == names_kept or m.names_len + size > m.names.len) return;
        m.starts[m.kept] = @intCast(m.names_len);
        m.kept += 1;
        @memcpy(m.names[m.names_len..][0..name.len], name);
        m.names_len += name.len;
        if (is_dir) {
            m.names[m.names_len] = '/';
            m.names_len += 1;
        }
        m.names[m.names_len] = 0;
        m.names_len += 1;
    }

    /// The kept name that starts at `start`, with its `/`.
    fn nameAt(m: *const Matches, start: u16) []const u8 {
        var end: usize = start;
        while (m.names[end] != 0) end += 1;
        return m.names[start..end];
    }

    fn before(m: *const Matches, one: u16, two: u16) bool {
        const first = m.nameAt(one);
        const second = m.nameAt(two);
        return m.unicode_base.CompareFolded(first.ptr, first.len, second.ptr, second.len) < 0;
    }

    /// The kept names in order, in any case: few enough to insert each in
    /// its place.
    fn sort(m: *Matches) void {
        var next: usize = 1;
        while (next < m.kept) : (next += 1) {
            const moving = m.starts[next];
            var at = next;
            while (at > 0 and m.before(moving, m.starts[at - 1])) : (at -= 1) m.starts[at] = m.starts[at - 1];
            m.starts[at] = moving;
        }
    }
};

/// Ctrl-\\: what has been typed goes to the reader, and the read after
/// it ends. A window's close gadget is the same thing said with the
/// pointer, so the handler sends this when one is used.
pub const END_OF_INPUT: u8 = 0x1C;

pub const Editor = struct {
    /// unicode.library: the cells a character takes, and its folding.
    unicode_base: *UnicodeBase,
    sink: Sink,
    raw: bool = false,

    /// Input waiting for READs, a ring.
    ready: [ready_size]u8 = undefined,
    ready_start: usize = 0,
    ready_len: usize = 0,
    /// How many LFs `ready` holds (whole lines).
    lines: usize = 0,
    /// Ctrl-\ was typed: the end comes after what `ready` holds.
    eof: bool = false,

    /// The line being typed, and the cursor in it (the terminal's cursor
    /// is always there, relative to the line's start).
    line: [max_line]u8 = undefined,
    len: usize = 0,
    cursor: usize = 0,
    kill: [max_line]u8 = undefined,
    kill_len: usize = 0,
    history: History = .{},
    /// The history line shown (0: the newest), null when not in it.
    scan: ?usize = null,
    /// Where a Tab's names come from; none, and a Tab beeps.
    completer: ?Completer = null,
    matches: Matches = .{},
    /// The last key was a Tab that left several names: the next one lists
    /// them.
    tabbed: bool = false,

    esc: enum { none, esc, csi, ss3 } = .none,
    /// The bytes of a character not yet whole.
    partial: [4]u8 = undefined,
    partial_len: usize = 0,
    param: [8]u8 = undefined,
    param_len: usize = 0,
    intermediate: u8 = 0,
    /// The last byte was CR: a LF right after it belongs to it.
    after_cr: bool = false,
    /// Break signals typed (SIGBREAKF_CTRL_C..F), for the handler.
    breaks: u32 = 0,
    /// Ctrl-S was typed: what programs write is to stand still until the
    /// next character comes in, whatever it is. The handler is what holds
    /// the writes - the editor only knows the key was pressed.
    hold: bool = false,
    /// Text handed to this console to go in as though it were typed, and
    /// where the next character of it is.
    pushed: [pushed_size]u8 = undefined,
    pushed_start: usize = 0,
    pushed_len: usize = 0,

    out: [512]u8 = undefined,
    out_len: usize = 0,

    /// What has been written since the last newline: the prompt, as far as
    /// the terminal is concerned. When something else writes while a READ
    /// is waiting, this is put back so the line the cursor sits on still
    /// reads as a prompt.
    prompt: [prompt_max]u8 = undefined,
    prompt_len: usize = 0,
    /// A READ is waiting, so the line on the screen is one somebody is
    /// being asked to type into. The handler sets it.
    waiting: bool = false,

    /// A fresh start for the first open: no input, the node's mode. The
    /// history stays.
    pub fn reset(ed: *Editor, raw: bool) void {
        ed.raw = raw;
        ed.ready_start = 0;
        ed.ready_len = 0;
        ed.lines = 0;
        ed.eof = false;
        ed.len = 0;
        ed.cursor = 0;
        ed.scan = null;
        ed.esc = .none;
        ed.partial_len = 0;
        ed.after_cr = false;
        ed.breaks = 0;
        ed.hold = false;
        ed.prompt_len = 0;
        ed.waiting = false;
    }

    // --- Output ---

    fn emit(ed: *Editor, bytes: []const u8) void {
        var rest = bytes;
        while (rest.len > 0) {
            if (ed.out_len == ed.out.len) ed.flush();
            const n = @min(rest.len, ed.out.len - ed.out_len);
            @memcpy(ed.out[ed.out_len..][0..n], rest[0..n]);
            ed.out_len += n;
            rest = rest[n..];
        }
    }

    /// What was emitted, to the sink.
    pub fn flush(ed: *Editor) void {
        if (ed.out_len == 0) return;
        ed.sink.write(ed.sink.ctx, ed.out[0..ed.out_len]);
        ed.out_len = 0;
    }

    fn cursorMove(ed: *Editor, n: usize, direction: u8) void {
        if (n == 0) return;
        var b: [16]u8 = undefined;
        ed.emit(std.fmt.bufPrint(&b, "\x1b[{d}{c}", .{ n, direction }) catch unreachable);
    }

    fn moveLeft(ed: *Editor, n: usize) void {
        ed.cursorMove(n, 'D');
    }

    fn moveRight(ed: *Editor, n: usize) void {
        ed.cursorMove(n, 'C');
    }

    /// The program's output. In cooked mode LF goes out as CR LF, and a
    /// line being typed is set aside: the output on a line of its own,
    /// the typed line again below it.
    pub fn write(ed: *Editor, data: []const u8) void {
        // Something is on the line the cursor sits on - a prompt, a line
        // being typed, or both - and a READ is waiting for it to be
        // answered. Whatever is written now goes below it, and the line is
        // put back underneath so the terminal still reads as a prompt.
        // Without this a background CLI's output buries the foreground
        // shell's prompt and the console looks stuck.
        // A line being typed is on the screen whether or not a READ is
        // waiting for it. A bare prompt only counts when one is, or every
        // ordinary write would bounce its own tail around.
        const held = !ed.raw and (ed.len > 0 or (ed.waiting and ed.prompt_len > 0));
        const kept = ed.prompt_len;
        if (held) {
            // The line goes off the screen rather than being left above:
            // a background CLI writing line by line would otherwise leave
            // a copy of the prompt between every one of them.
            ed.emit("\r\x1b[K");
        }
        if (ed.raw) {
            ed.emit(data);
        } else {
            var start: usize = 0;
            for (data, 0..) |b, i| {
                if (b != '\n') continue;
                ed.emit(data[start..i]);
                ed.emit("\r\n");
                start = i + 1;
            }
            ed.emit(data[start..]);
        }
        if (held) {
            if (data.len > 0 and data[data.len - 1] != '\n') ed.emit("\r\n");
            ed.emit(ed.prompt[0..kept]);
            ed.emit(ed.line[0..ed.len]);
            ed.moveLeft(cellsOf(ed.unicode_base, ed.line[ed.cursor..ed.len]));
            return; // the line still reads as it did: the prompt is unchanged
        }
        ed.trackPrompt(data);
    }

    /// The tail of what was written, after the last newline in it. That is
    /// the prompt a READ will be answered under.
    fn trackPrompt(ed: *Editor, data: []const u8) void {
        var tail = data;
        var fresh = false;
        if (std.mem.lastIndexOfScalar(u8, data, '\n')) |at| {
            tail = data[at + 1 ..];
            fresh = true;
        }
        if (fresh) ed.prompt_len = 0;
        if (tail.len >= ed.prompt.len) {
            // Only the end of it can be on the line anyway, from where a
            // character starts.
            var cut = tail[tail.len - ed.prompt.len ..];
            while (cut.len > 0 and cut[0] & 0xC0 == 0x80) cut = cut[1..];
            @memcpy(ed.prompt[0..cut.len], cut);
            ed.prompt_len = cut.len;
            return;
        }
        if (ed.prompt_len + tail.len > ed.prompt.len) {
            var drop = ed.prompt_len + tail.len - ed.prompt.len;
            while (drop < ed.prompt_len and ed.prompt[drop] & 0xC0 == 0x80) drop += 1;
            std.mem.copyForwards(u8, ed.prompt[0 .. ed.prompt_len - drop], ed.prompt[drop..ed.prompt_len]);
            ed.prompt_len -= drop;
        }
        @memcpy(ed.prompt[ed.prompt_len..][0..tail.len], tail);
        ed.prompt_len += tail.len;
    }

    // --- Input for READs ---

    fn push(ed: *Editor, bytes: []const u8) bool {
        if (ed.ready_len + bytes.len > ready_size) return false;
        for (bytes) |b| {
            ed.ready[(ed.ready_start + ed.ready_len) % ready_size] = b;
            ed.ready_len += 1;
            if (b == '\n') ed.lines += 1;
        }
        return true;
    }

    // --- Text pushed in from elsewhere ---

    /// Where pushed text goes: in front of what is already waiting, or
    /// behind it.
    pub const Push = enum { first, last };

    /// Text to be typed into this console by something other than a
    /// keyboard. False: it does not fit, and none of it was taken - the
    /// caller is told a number, so half of a line would be worse than
    /// none.
    pub fn pushIn(ed: *Editor, text: []const u8, at: Push) bool {
        if (text.len == 0 or ed.pushed_len + text.len > pushed_size) return false;
        if (at == .first) ed.pushed_start = (ed.pushed_start + pushed_size - text.len) % pushed_size;
        const from = if (at == .first) ed.pushed_start else (ed.pushed_start + ed.pushed_len) % pushed_size;
        for (text, 0..) |b, i| ed.pushed[(from + i) % pushed_size] = b;
        ed.pushed_len += text.len;
        return true;
    }

    /// Text is waiting to go in.
    pub fn pushedIn(ed: *const Editor) bool {
        return ed.pushed_len > 0;
    }

    /// The next character of it, if there is one and there is room for it
    /// to be typed. Null while the line is full, so pushed text waits
    /// rather than being lost - a person typing would have to wait too.
    pub fn nextPushed(ed: *Editor) ?u8 {
        if (ed.pushed_len == 0) return null;
        if (ed.raw) {
            if (ed.ready_len == ready_size) return null;
        } else if (ed.len + 4 >= max_line or ed.ready_len + ed.len + 5 > ready_size) {
            // The line being typed has to fit the queue whole, with the
            // LF that ends it - and room for a whole character, which may
            // be what this byte starts.
            return null;
        }
        const c = ed.pushed[ed.pushed_start];
        ed.pushed_start = (ed.pushed_start + 1) % pushed_size;
        ed.pushed_len -= 1;
        return c;
    }

    /// Everything pushed in and not yet typed.
    pub fn dropPushed(ed: *Editor) void {
        ed.pushed_len = 0;
        ed.pushed_start = 0;
    }

    /// Whole lines waiting, as WAIT_CHAR counts them: text pushed in and
    /// not yet typed counts as one more, since it is about to become one.
    pub fn lineCount(ed: *const Editor) usize {
        return ed.lines + @intFromBool(ed.pushed_len > 0);
    }

    /// Whether a READ can be answered now (and WAIT_CHAR says yes):
    /// cooked, a whole line or the end; raw, any byte.
    pub fn readable(ed: *const Editor) bool {
        if (ed.eof) return true;
        return if (ed.raw) ed.ready_len > 0 else ed.lines > 0;
    }

    /// A READ's bytes (after `readable`): cooked, up to the end of one
    /// line (the rest stays); raw, what is there. 0 is the end.
    pub fn read(ed: *Editor, dest: []u8) usize {
        if (ed.ready_len == 0) {
            ed.eof = false;
            return 0;
        }
        var n: usize = 0;
        while (n < dest.len and ed.ready_len > 0) {
            const b = ed.ready[ed.ready_start];
            ed.ready_start = (ed.ready_start + 1) % ready_size;
            ed.ready_len -= 1;
            dest[n] = b;
            n += 1;
            if (b == '\n') {
                ed.lines -= 1;
                if (!ed.raw) break;
            }
        }
        return n;
    }

    /// SCREEN_MODE: into raw mode, what was typed so far goes to the
    /// reader as it is.
    pub fn setRaw(ed: *Editor, on: bool) void {
        if (on and !ed.raw and ed.len > 0) {
            _ = ed.push(ed.line[0..ed.len]);
            ed.len = 0;
            ed.cursor = 0;
        }
        ed.raw = on;
        ed.esc = .none;
    }

    // --- Keys ---

    /// A byte from the terminal.
    pub fn key(ed: *Editor, c: u8) void {
        // Any character at all lets held output go again - which is what
        // Ctrl-Q is, and why it needs nothing of its own. Ctrl-S sets it
        // again below.
        ed.hold = false;
        if (c >= 3 and c <= 6) {
            ed.breaks |= exec.SIGBREAKF_CTRL_C << @intCast(c - 3);
            // A break stops text that is being typed in from elsewhere,
            // and takes the part of it already on the line with it.
            if (ed.pushed_len > 0) {
                ed.dropPushed();
                if (!ed.raw) ed.replace("", 0);
            }
            if (!ed.raw) return;
        }
        if (ed.raw) {
            if (!ed.push(&.{c})) ed.emit(&.{BEL});
            return;
        }
        const after_cr = ed.after_cr;
        ed.after_cr = false;
        const tabbed = ed.tabbed;
        ed.tabbed = false;
        // A byte past 0x7F is part of a character, and breaks off a
        // sequence it lands in.
        if (c >= 0x80) {
            ed.esc = .none;
            ed.partial[ed.partial_len] = c;
            ed.partial_len += 1;
            ed.takePartial();
            return;
        }
        // Any other byte ends a character that was begun: its bytes go in
        // as they came.
        while (ed.partial_len > 0) ed.insertHeld(utf8.read(ed.partial[0..ed.partial_len]).length);
        switch (ed.esc) {
            .esc => {
                ed.esc = switch (c) {
                    '[' => .csi,
                    'O' => .ss3,
                    else => .none,
                };
                ed.param_len = 0;
                ed.intermediate = 0;
                return;
            },
            .csi => return ed.csiByte(c),
            .ss3 => {
                ed.esc = .none;
                return ed.sequence(c, 0, 0);
            },
            .none => {},
        }
        switch (c) {
            ESC => ed.esc = .esc,
            '\r' => {
                ed.commit();
                ed.after_cr = true;
            },
            '\n' => if (!after_cr) ed.commit(),
            0x08, 0x7F => if (ed.cursor > 0) ed.remove(stepBack(ed.unicode_base, ed.line[0..ed.len], ed.cursor), ed.cursor),
            0x01 => ed.home(),
            0x1A => ed.end(),
            0x02 => ed.bottom(),
            0x18 => ed.replace("", 0),
            0x0B => {
                ed.kill_len = ed.len - ed.cursor;
                @memcpy(ed.kill[0..ed.kill_len], ed.line[ed.cursor..ed.len]);
                ed.remove(ed.cursor, ed.len);
            },
            0x19 => ed.insert(ed.kill[0..ed.kill_len]),
            0x15 => ed.remove(0, ed.cursor),
            0x17 => {
                var start = ed.cursor;
                while (start > 0 and ed.line[start - 1] == ' ') start -= 1;
                while (start > 0 and ed.line[start - 1] != ' ') start -= 1;
                ed.remove(start, ed.cursor);
            },
            0x12 => ed.search(),
            0x13 => ed.hold = true, // Ctrl-S: hold what is written
            // Ctrl-Q: nothing to do. Any key at all lets held output go
            // again, and this is a key like another; it is here so that it
            // is not typed into the line, which is what a person pressing
            // it means by it.
            0x11 => {},
            END_OF_INPUT => ed.endOfInput(),
            '\t' => ed.complete(tabbed),
            0x20...0x7E => ed.insert(&.{c}),
            else => {},
        }
    }

    /// The held bytes into the line, as far as they make characters: a
    /// character whole, bytes that are no UTF-8 as `utf8.read` takes them,
    /// a sequence right so far kept for the next byte.
    fn takePartial(ed: *Editor) void {
        while (ed.partial_len > 0) {
            const held = ed.partial[0..ed.partial_len];
            const step = utf8.decode(held);
            switch (step.kind) {
                .short => return,
                .char => ed.insertHeld(step.length),
                .broken => ed.insertHeld(utf8.read(held).length),
            }
        }
    }

    /// The first `length` held bytes into the line, and let go.
    fn insertHeld(ed: *Editor, length: usize) void {
        var piece: [4]u8 = undefined;
        @memcpy(piece[0..length], ed.partial[0..length]);
        const rest = ed.partial_len - length;
        for (0..rest) |place| ed.partial[place] = ed.partial[length + place];
        ed.partial_len = rest;
        ed.insert(piece[0..length]);
    }

    /// A byte of an ESC [ (or CSI) sequence.
    fn csiByte(ed: *Editor, c: u8) void {
        if (c >= 0x30 and c <= 0x3F) {
            if (ed.param_len < ed.param.len) {
                ed.param[ed.param_len] = c;
                ed.param_len += 1;
            }
            return;
        }
        if (c >= 0x20 and c <= 0x2F) {
            ed.intermediate = c;
            return;
        }
        ed.esc = .none;
        if (c < 0x40 or c > 0x7E) return; // broken off
        var numbers = [2]usize{ 0, 0 };
        var which: usize = 0;
        for (ed.param[0..ed.param_len]) |p| {
            if (p == ';') {
                which = 1;
            } else if (p >= '0' and p <= '9') {
                numbers[which] = numbers[which] *| 10 +| (p - '0');
            }
        }
        ed.sequence(c, numbers[0], numbers[1]);
    }

    fn sequence(ed: *Editor, final: u8, first: usize, modifier: usize) void {
        switch (final) {
            'A' => if (modifier == 2) ed.search() else ed.older(),
            'B' => if (modifier == 2) ed.bottom() else ed.newer(),
            'C' => if (modifier == 2) ed.end() else if (ed.cursor < ed.len) {
                const to = stepOver(ed.unicode_base, ed.line[0..ed.len], ed.cursor);
                ed.moveRight(cellsOf(ed.unicode_base, ed.line[ed.cursor..to]));
                ed.cursor = to;
            },
            'D' => if (modifier == 2) ed.home() else if (ed.cursor > 0) {
                const to = stepBack(ed.unicode_base, ed.line[0..ed.len], ed.cursor);
                ed.moveLeft(cellsOf(ed.unicode_base, ed.line[to..ed.cursor]));
                ed.cursor = to;
            },
            'H' => ed.home(),
            'F' => ed.end(),
            'T' => ed.search(),
            '~' => switch (first) {
                1, 7 => ed.home(),
                4, 8 => ed.end(),
                3 => if (ed.cursor < ed.len) ed.remove(ed.cursor, stepOver(ed.unicode_base, ed.line[0..ed.len], ed.cursor)),
                else => {},
            },
            else => {},
        }
    }

    // --- Editing ---

    fn insert(ed: *Editor, text: []const u8) void {
        if (text.len == 0) return;
        if (ed.len + text.len > max_line - 1) return ed.emit(&.{BEL});
        std.mem.copyBackwards(u8, ed.line[ed.cursor + text.len .. ed.len + text.len], ed.line[ed.cursor..ed.len]);
        @memcpy(ed.line[ed.cursor..][0..text.len], text);
        ed.len += text.len;
        ed.emit(ed.line[ed.cursor..ed.len]);
        ed.cursor += text.len;
        ed.moveLeft(cellsOf(ed.unicode_base, ed.line[ed.cursor..ed.len]));
    }

    /// line[from..to] out (from is at most the cursor), the cursor at
    /// `from`, the rest redrawn.
    fn remove(ed: *Editor, from: usize, to: usize) void {
        if (from == to) return;
        ed.moveLeft(cellsOf(ed.unicode_base, ed.line[from..ed.cursor]));
        std.mem.copyForwards(u8, ed.line[from .. ed.len - (to - from)], ed.line[to..ed.len]);
        ed.len -= to - from;
        ed.cursor = from;
        ed.emit(ed.line[from..ed.len]);
        ed.emit("\x1b[K");
        ed.moveLeft(cellsOf(ed.unicode_base, ed.line[from..ed.len]));
    }

    /// The whole line becomes `text`, the cursor at `at`, where a
    /// character of it starts.
    fn replace(ed: *Editor, text: []const u8, at: usize) void {
        ed.moveLeft(cellsOf(ed.unicode_base, ed.line[0..ed.cursor]));
        const n = utf8.cut(text, max_line - 1);
        std.mem.copyForwards(u8, ed.line[0..n], text[0..n]);
        ed.len = n;
        ed.emit(ed.line[0..n]);
        ed.emit("\x1b[K");
        ed.cursor = @min(at, n);
        ed.moveLeft(cellsOf(ed.unicode_base, ed.line[ed.cursor..n]));
    }

    fn home(ed: *Editor) void {
        ed.moveLeft(cellsOf(ed.unicode_base, ed.line[0..ed.cursor]));
        ed.cursor = 0;
    }

    fn end(ed: *Editor) void {
        ed.moveRight(cellsOf(ed.unicode_base, ed.line[ed.cursor..ed.len]));
        ed.cursor = ed.len;
    }

    /// An empty line, below the newest of the history.
    fn bottom(ed: *Editor) void {
        ed.replace("", 0);
        ed.scan = null;
    }

    fn older(ed: *Editor) void {
        const next = if (ed.scan) |s| s + 1 else 0;
        const text = ed.history.entry(next) orelse return ed.emit(&.{BEL});
        ed.scan = next;
        ed.replace(text, text.len);
    }

    fn newer(ed: *Editor) void {
        const s = ed.scan orelse return ed.emit(&.{BEL});
        if (s == 0) {
            ed.scan = null;
            return ed.replace("", 0);
        }
        ed.scan = s - 1;
        const text = ed.history.entry(s - 1).?;
        ed.replace(text, text.len);
    }

    /// An older line that starts with the text before the cursor; the
    /// cursor stays after that prefix, so the next search uses it too.
    fn search(ed: *Editor) void {
        const prefix_len = ed.cursor;
        var i: usize = if (ed.scan) |s| s + 1 else 0;
        while (ed.history.entry(i)) |text| : (i += 1) {
            if (foldedPrefix(ed.unicode_base, text, ed.line[0..prefix_len])) |matched| {
                ed.scan = i;
                return ed.replace(text, matched);
            }
        }
        ed.emit(&.{BEL});
    }

    // --- Completion ---

    /// Tab: the word before the cursor completed from the names in its
    /// directory (the file's header says how). `again`: the key before was
    /// a Tab that left several.
    fn complete(ed: *Editor, again: bool) void {
        const completer = ed.completer orelse return ed.emit(&.{BEL});
        var word: usize = 0;
        var quoted = false;
        for (ed.line[0..ed.cursor], 0..) |c, at| {
            if (c == '"') {
                quoted = !quoted;
                word = at + 1;
            } else if (!quoted and (c == ' ' or c == '=')) {
                word = at + 1;
            }
        }
        var name = word;
        for (ed.line[word..ed.cursor], word..) |c, at| {
            if (c == '/' or c == ':') name = at + 1;
        }
        const m = &ed.matches;
        m.reset(ed.unicode_base, ed.line[name..ed.cursor]);
        if (!completer.list(completer.ctx, ed.line[word..name], m) or m.count == 0) return ed.emit(&.{BEL});
        const common = m.common[0..m.common_len];
        const typed = ed.cursor - name;
        if (m.count > 1 and charsOf(common) <= charsOf(ed.line[name..ed.cursor])) {
            ed.tabbed = true;
            if (again) return ed.listMatches(completer.columns(completer.ctx));
            return ed.emit(&.{BEL});
        }
        // In place of the name typed: the name, or as far as all of them
        // agree, and after the only one what follows it.
        var piece: [dos.name_max + 2]u8 = undefined;
        @memcpy(piece[0..common.len], common);
        var size = common.len;
        const opens = !quoted and hasSpace(common);
        if (m.count == 1) {
            if (m.dir) {
                piece[size] = '/';
                size += 1;
            } else {
                if (quoted or opens) {
                    piece[size] = '"';
                    size += 1;
                }
                piece[size] = ' ';
                size += 1;
            }
        }
        if (ed.len - typed + size + @intFromBool(opens) > max_line - 1) return ed.emit(&.{BEL});
        ed.splice(name, ed.cursor, piece[0..size]);
        if (opens) {
            const after = ed.cursor + 1;
            ed.splice(word, word, "\"");
            ed.moveRight(cellsOf(ed.unicode_base, ed.line[ed.cursor..after]));
            ed.cursor = after;
        }
        ed.tabbed = m.count > 1;
    }

    /// line[from..to] replaced with `text`, which the caller has made sure
    /// fits, `from` no further than the cursor: the cursor after it, the
    /// rest of the line drawn again.
    fn splice(ed: *Editor, from: usize, to: usize, text: []const u8) void {
        const rest = ed.len - to;
        const was = ed.len;
        const at = from + text.len;
        ed.moveLeft(cellsOf(ed.unicode_base, ed.line[from..ed.cursor]));
        if (at > to) {
            var moved = rest;
            while (moved > 0) {
                moved -= 1;
                ed.line[at + moved] = ed.line[to + moved];
            }
        } else {
            for (0..rest) |moved| ed.line[at + moved] = ed.line[to + moved];
        }
        @memcpy(ed.line[from..at], text);
        ed.len = at + rest;
        ed.emit(ed.line[from..ed.len]);
        if (ed.len < was) ed.emit("\x1b[K");
        ed.cursor = at;
        ed.moveLeft(cellsOf(ed.unicode_base, ed.line[at..ed.len]));
    }

    /// The names that matched, sorted, in columns under the line - those
    /// kept, and how many more there were - then the prompt and the line
    /// again below them.
    fn listMatches(ed: *Editor, columns: usize) void {
        const m = &ed.matches;
        m.sort();
        var widest: usize = 0;
        for (m.starts[0..m.kept]) |start| {
            const shown = cellsOf(ed.unicode_base, m.nameAt(start));
            if (shown > widest) widest = shown;
        }
        const cell = widest + 2;
        const across = if (columns / cell > 0) columns / cell else 1;
        const rows = (m.kept + across - 1) / across;
        ed.moveRight(cellsOf(ed.unicode_base, ed.line[ed.cursor..ed.len]));
        ed.emit("\r\n");
        for (0..rows) |row| {
            for (0..across) |column| {
                const index = column * rows + row;
                if (index >= m.kept) break;
                const shown = m.nameAt(m.starts[index]);
                ed.emit(shown);
                if (index + rows < m.kept) ed.spaces(cell - cellsOf(ed.unicode_base, shown));
            }
            ed.emit("\r\n");
        }
        if (m.count > m.kept) {
            var digits: [20]u8 = undefined;
            ed.emit("(");
            ed.emit(decimal(&digits, m.count - m.kept));
            ed.emit(" more)\r\n");
        }
        ed.emit(ed.prompt[0..ed.prompt_len]);
        ed.emit(ed.line[0..ed.len]);
        ed.moveLeft(cellsOf(ed.unicode_base, ed.line[ed.cursor..ed.len]));
    }

    fn spaces(ed: *Editor, count: usize) void {
        const blank = "                ";
        var left = count;
        while (left > 0) {
            const now = if (left < blank.len) left else blank.len;
            ed.emit(blank[0..now]);
            left -= now;
        }
    }

    /// Enter: the line (and a LF) for the readers, into the history.
    fn commit(ed: *Editor) void {
        ed.moveRight(cellsOf(ed.unicode_base, ed.line[ed.cursor..ed.len]));
        ed.emit("\r\n");
        ed.history.add(ed.line[0..ed.len]);
        if (ed.ready_len + ed.len + 1 > ready_size) {
            ed.emit(&.{BEL}); // no room: the line is lost
        } else {
            _ = ed.push(ed.line[0..ed.len]);
            _ = ed.push("\n");
        }
        ed.len = 0;
        ed.cursor = 0;
        ed.scan = null;
    }

    /// The terminal itself has ended - its connection gone, its window
    /// closed: the end of the input in either mode, cooked as Ctrl-\ is,
    /// raw after what is there.
    pub fn inputEnded(ed: *Editor) void {
        if (ed.raw) {
            ed.eof = true;
            return;
        }
        ed.endOfInput();
    }

    /// Ctrl-\: what was typed goes to the reader without a LF, then the end.
    fn endOfInput(ed: *Editor) void {
        ed.moveRight(cellsOf(ed.unicode_base, ed.line[ed.cursor..ed.len]));
        ed.emit("\r\n");
        ed.history.add(ed.line[0..ed.len]);
        _ = ed.push(ed.line[0..ed.len]);
        ed.eof = true;
        ed.len = 0;
        ed.cursor = 0;
        ed.scan = null;
    }
};

fn hasSpace(text: []const u8) bool {
    for (text) |c| {
        if (c == ' ') return true;
    }
    return false;
}

/// `number` in decimal, in `digits`.
fn decimal(digits: *[20]u8, number: usize) []const u8 {
    var at: usize = digits.len;
    var left = number;
    while (true) {
        at -= 1;
        digits[at] = '0' + @as(u8, @intCast(left % 10));
        left /= 10;
        if (left == 0) break;
    }
    return digits[at..];
}
