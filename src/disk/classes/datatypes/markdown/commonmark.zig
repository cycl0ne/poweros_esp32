// SPDX-License-Identifier: MIT
//! Markdown as HTML: what CommonMark 0.31.2 makes of a document, and with
//! `gfm` what GitHub's Markdown makes of it besides, as cmark-gfm
//! 0.29.0.gfm.13 does - tables, struck-out text, lists of tasks, links
//! found in plain text, and the tags a page may not bring.
//!
//! **Blocks first, a line at a time**, as cmark reads them: the open
//! blocks the line goes on with - a quote's `>`, an item's indent, a
//! listing's fence -, then the blocks it starts, then the text it adds to
//! the innermost, or lazily to an open paragraph. A block is finished
//! when a line no longer goes on with it; a paragraph then gives up the
//! link definitions it starts with, a list learns whether it is loose.
//!
//! **Then the text of each paragraph, heading and cell**, a character
//! that may start something at a time: code spans, raw HTML and links in
//! angle brackets, links and pictures by the brackets that open them,
//! emphasis by its runs of delimiters, matched as CommonMark's "process
//! emphasis" matches them when a link closes and at the end.
//!
//! **Then HTML**, as cmark writes it, which is what CommonMark's
//! examples are: the specification's 652 and cmark-gfm's of the
//! extensions are this file's tests (`tests/spec.zig`). Raw HTML is
//! passed on as written, as cmark's `--unsafe` does: what a document
//! shows is html.library's, which runs no scripts.
//!
//! Everything is allocated in an arena on the caller's allocator and let
//! go when the HTML is written; the HTML is the caller's. Nothing
//! recurses, so a document nested a thousand quotes deep needs no more
//! stack than a flat one.

const std = @import("std");
const Allocator = std.mem.Allocator;
const utility = @import("sdk").utility;
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;
const utf8 = utility.utf8;
const entities = @import("html").entities;

pub const Options = struct {
    /// GitHub's extensions: tables, `~struck out~` text, lists of tasks,
    /// `www.` and `https://` addresses and e-mail addresses as links, and
    /// the tags a page may not bring (`<script>`, `<style>`, ...) written
    /// as text.
    gfm: bool = false,
    /// Each heading with the `id` GitHub gives it, for a link to
    /// `#its-name`.
    heading_ids: bool = false,
};

pub const Error = Allocator.Error;

/// `source` as HTML, as cmark writes it: the body of a page, no more.
/// The bytes are `gpa`'s, the caller's to free. unicode.library says what
/// a character is - a space, punctuation - and folds a link's label.
pub fn toHtml(gpa: Allocator, unicode_base: *UnicodeBase, source: []const u8, options: Options) Error![]u8 {
    return convert(gpa, unicode_base, source, options, false);
}

/// `source` as a page of HTML: its head - UTF-8, titled by its first
/// heading - and the body `toHtml` writes. The bytes are `gpa`'s.
pub fn toPage(gpa: Allocator, unicode_base: *UnicodeBase, source: []const u8, options: Options) Error![]u8 {
    return convert(gpa, unicode_base, source, options, true);
}

fn convert(gpa: Allocator, unicode_base: *UnicodeBase, source: []const u8, options: Options, page: bool) Error![]u8 {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    var parser: Parser = .{ .arena = arena_state.allocator(), .unicode_base = unicode_base, .options = options };
    try parser.begin();
    try parser.feed(source);
    try parser.finish();

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    try out.ensureTotalCapacity(gpa, source.len + source.len / 2 + 256);
    var writer: Writer = .{ .gpa = gpa, .out = &out, .parser = &parser };
    if (page) {
        try writer.put("<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"utf-8\">\n");
        if (firstHeading(parser.root)) |heading| {
            const name = try plainText(parser.arena, heading);
            if (name.len > 0) {
                try writer.put("<title>");
                try writer.escape(name);
                try writer.put("</title>\n");
            }
        }
        try writer.put("</head>\n<body>\n");
    }
    try writer.document(parser.root);
    if (page) try writer.put("</body>\n</html>\n");
    return out.toOwnedSlice(gpa);
}

// --- the tree -----------------------------------------------------------------

const Kind = enum(u8) {
    // Blocks.
    document,
    block_quote,
    list,
    item,
    code_block,
    html_block,
    paragraph,
    heading,
    thematic_break,
    table,
    table_row,
    table_cell,
    // What is inside a paragraph, a heading or a cell.
    text,
    softbreak,
    linebreak,
    code,
    html_inline,
    emph,
    strong,
    link,
    image,
    strikethrough,
};

const Align = enum(u8) { none, left, center, right };

const Task = enum(u8) { none, open, done };

const ListData = struct {
    ordered: bool = false,
    /// `-`, `+` or `*` of a list of bullets.
    bullet: u8 = 0,
    /// `.` or `)` of a numbered list.
    delimiter: u8 = 0,
    start: u32 = 1,
    /// The columns before the marker, and from it to the item's text.
    marker_offset: usize = 0,
    padding: usize = 0,
    tight: bool = false,
    /// An item's box, under `gfm`.
    task: Task = .none,
};

const Node = struct {
    kind: Kind,
    parent: ?*Node = null,
    first: ?*Node = null,
    last: ?*Node = null,
    prev: ?*Node = null,
    next: ?*Node = null,
    open: bool = true,
    last_line_blank: bool = false,
    last_line_checked: bool = false,
    start_line: usize = 0,
    /// The lines of a paragraph, a heading, a listing, raw HTML, a cell.
    content: std.ArrayList(u8) = .empty,
    /// What text, code and raw HTML are; a link's or a picture's address;
    /// a listing's text.
    literal: []const u8 = "",
    /// A link's or a picture's title; a fenced listing's info string.
    title: []const u8 = "",
    list: ListData = .{},
    fenced: bool = false,
    fence_char: u8 = 0,
    fence_length: usize = 0,
    fence_offset: usize = 0,
    level: u8 = 0,
    setext: bool = false,
    html_type: u8 = 0,
    /// A table's columns and how each is aligned.
    aligns: []const Align = &.{},
    /// A table's row of heads.
    header: bool = false,
    /// A cell's column.
    column: usize = 0,
    /// A paragraph tried as a table's head already.
    visited: bool = false,
    /// A table's rows, and the cells of them the document gave.
    rows: usize = 0,
    given_cells: usize = 0,
};

/// The most empty cells a table is filled up with, as cmark-gfm limits
/// them: a document of short rows under a wide head does not take all
/// memory.
const most_filled_cells = 0x80000;

fn appendChild(parent: *Node, child: *Node) void {
    child.parent = parent;
    child.next = null;
    child.prev = parent.last;
    if (parent.last) |last| last.next = child else parent.first = child;
    parent.last = child;
}

fn unlink(node: *Node) void {
    if (node.prev) |prev| prev.next = node.next else if (node.parent) |parent| parent.first = node.next;
    if (node.next) |next| next.prev = node.prev else if (node.parent) |parent| parent.last = node.prev;
    node.parent = null;
    node.prev = null;
    node.next = null;
}

fn insertAfter(node: *Node, sibling: *Node) void {
    sibling.parent = node.parent;
    sibling.prev = node;
    sibling.next = node.next;
    if (node.next) |next| next.prev = sibling else if (node.parent) |parent| parent.last = sibling;
    node.next = sibling;
}

fn insertBefore(node: *Node, sibling: *Node) void {
    sibling.parent = node.parent;
    sibling.next = node;
    sibling.prev = node.prev;
    if (node.prev) |prev| prev.next = sibling else if (node.parent) |parent| parent.first = sibling;
    node.prev = sibling;
}

/// The node after `node` in the tree under `top`, its children first
/// where `down`.
fn nextInTree(node: *Node, top: *Node, down: bool) ?*Node {
    if (down) if (node.first) |first| return first;
    var at = node;
    while (at != top) {
        if (at.next) |next| return next;
        at = at.parent orelse return null;
    }
    return null;
}

fn holdsBlocks(kind: Kind) bool {
    return switch (kind) {
        .document, .block_quote, .list, .item, .table, .table_row => true,
        else => false,
    };
}

fn acceptsLines(kind: Kind) bool {
    return kind == .paragraph or kind == .heading or kind == .code_block;
}

fn canContain(parent: Kind, child: Kind) bool {
    return switch (parent) {
        .document, .block_quote, .item => switch (child) {
            .block_quote, .list, .code_block, .html_block, .paragraph, .heading, .thematic_break, .table => true,
            else => false,
        },
        .list => child == .item,
        .table => child == .table_row,
        .table_row => child == .table_cell,
        else => false,
    };
}

// --- characters ---------------------------------------------------------------

fn isSpaceOrTab(c: u8) bool {
    return c == ' ' or c == '\t';
}

fn isLineEnd(c: u8) bool {
    return c == '\n' or c == '\r';
}

/// cmark's `isspace`: a space, a tab, a line's end, a vertical tab, a
/// form feed.
fn isSpace(c: u8) bool {
    return c == ' ' or (c >= 0x09 and c <= 0x0D);
}

/// The ASCII punctuation a backslash escapes.
fn isPunct(c: u8) bool {
    return (c >= 33 and c <= 47) or (c >= 58 and c <= 64) or (c >= 91 and c <= 96) or (c >= 123 and c <= 126);
}

fn isAlpha(c: u8) bool {
    return (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z');
}

fn isDigit(c: u8) bool {
    return c >= '0' and c <= '9';
}

fn isAlnum(c: u8) bool {
    return isAlpha(c) or isDigit(c);
}

/// Unicode white space as CommonMark says it: a space of any width (Zs),
/// a tab, a line feed, a form feed, a carriage return.
fn isUnicodeSpace(unicode_base: *UnicodeBase, char: u32) bool {
    if (char < 0x80) return char == ' ' or char == '\t' or char == '\n' or char == 0x0C or char == '\r';
    return unicode_base.CharClass(char) == .space;
}

/// Unicode punctuation as CommonMark 0.31 says it: punctuation (P) or a
/// symbol (S).
fn isUnicodePunct(unicode_base: *UnicodeBase, char: u32) bool {
    if (char < 0x80) return isPunct(@intCast(char));
    return switch (unicode_base.CharClass(char)) {
        .punctuation, .symbol, .dash, .open => true,
        else => false,
    };
}

/// Punctuation alone (P), as cmark-gfm's address finder takes it.
fn isUnicodePunctOnly(unicode_base: *UnicodeBase, char: u32) bool {
    if (char < 0x80) return isPunct(@intCast(char));
    return switch (unicode_base.CharClass(char)) {
        .punctuation, .dash, .open => true,
        else => false,
    };
}

const whitespace = " \t\n\r\x0B\x0C";

fn startsWithIgnoringCase(text: []const u8, prefix: []const u8) bool {
    return text.len >= prefix.len and std.ascii.eqlIgnoreCase(text[0..prefix.len], prefix);
}

// --- blocks -------------------------------------------------------------------

const Ref = struct { url: []const u8, title: []const u8 };

/// The longest run of backticks a code span is looked for with; cmark's.
const most_backticks = 1000;

const Parser = struct {
    arena: Allocator,
    unicode_base: *UnicodeBase,
    options: Options,
    root: *Node = undefined,
    /// The innermost open block.
    current: *Node = undefined,
    refs: std.StringHashMapUnmanaged(Ref) = .empty,
    /// The line being read, with its `\n`.
    line: []const u8 = "",
    line_number: usize = 0,
    /// Where in the line, in bytes and in columns (a tab to the next
    /// stop of four).
    offset: usize = 0,
    column: usize = 0,
    first_nonspace: usize = 0,
    first_nonspace_column: usize = 0,
    indent: usize = 0,
    blank: bool = false,
    /// A tab counted as columns only in part.
    partially_consumed_tab: bool = false,
    thematic_break_kill_pos: usize = 0,
    /// Where the last run of backticks of each length starts, for code
    /// spans: no closer is looked for twice.
    backticks: []usize = &.{},
    /// The headings' names given so far, for GitHub's `-1`, `-2`.
    slugs: std.StringHashMapUnmanaged(usize) = .empty,

    fn begin(p: *Parser) Error!void {
        p.root = try p.newNode(.document);
        p.current = p.root;
    }

    fn newNode(p: *Parser, kind: Kind) Error!*Node {
        const node = try p.arena.create(Node);
        node.* = .{ .kind = kind };
        return node;
    }

    fn peek(p: *const Parser, at: usize) u8 {
        return if (at < p.line.len) p.line[at] else 0;
    }

    /// The document a line at a time: each line ends in `\n` whatever it
    /// ended in, a NUL is U+FFFD, a byte order mark at the start is
    /// left out.
    fn feed(p: *Parser, source: []const u8) Error!void {
        var text = source;
        if (std.mem.startsWith(u8, text, utf8.byte_order_mark)) text = text[utf8.byte_order_mark.len..];
        var line: std.ArrayList(u8) = .empty;
        var at: usize = 0;
        while (at < text.len) {
            var end = at;
            while (end < text.len and text[end] != '\n' and text[end] != '\r') end += 1;
            line.clearRetainingCapacity();
            const part = text[at..end];
            if (std.mem.indexOfScalar(u8, part, 0) == null) {
                try line.appendSlice(p.arena, part);
            } else for (part) |c| {
                if (c == 0) try line.appendSlice(p.arena, "\u{FFFD}") else try line.append(p.arena, c);
            }
            try line.append(p.arena, '\n');
            try p.processLine(line.items);
            at = end;
            if (at < text.len and text[at] == '\r') at += 1;
            if (at < text.len and text[at] == '\n' and (at == end or text[at - 1] == '\r')) at += 1;
        }
    }

    fn processLine(p: *Parser, line: []const u8) Error!void {
        p.line = line;
        p.offset = 0;
        p.column = 0;
        p.first_nonspace = 0;
        p.first_nonspace_column = 0;
        p.thematic_break_kill_pos = 0;
        p.indent = 0;
        p.blank = false;
        p.partially_consumed_tab = false;
        p.line_number += 1;

        var all_matched = false;
        const last_matched = (try p.checkOpenBlocks(&all_matched)) orelse return;
        var container = last_matched;
        try p.openNewBlocks(&container, all_matched);
        try p.addTextToContainer(container, last_matched);
    }

    fn findFirstNonspace(p: *Parser) void {
        if (p.first_nonspace <= p.offset) {
            p.first_nonspace = p.offset;
            p.first_nonspace_column = p.column;
            var to_tab = 4 - (p.column % 4);
            while (true) {
                const c = p.peek(p.first_nonspace);
                if (c == ' ') {
                    p.first_nonspace += 1;
                    p.first_nonspace_column += 1;
                    to_tab -= 1;
                    if (to_tab == 0) to_tab = 4;
                } else if (c == '\t') {
                    p.first_nonspace += 1;
                    p.first_nonspace_column += to_tab;
                    to_tab = 4;
                } else break;
            }
        }
        p.indent = p.first_nonspace_column -| p.column;
        p.blank = isLineEnd(p.peek(p.first_nonspace));
    }

    /// On by `count` bytes, or by `count` columns where `columns`: a tab
    /// then counts for as many columns as it takes to its stop, and may
    /// be used in part.
    fn advanceOffset(p: *Parser, count_in: usize, columns: bool) void {
        var count = count_in;
        while (count > 0) {
            const c = p.peek(p.offset);
            if (c == 0) break;
            if (c == '\t') {
                const to_tab = 4 - (p.column % 4);
                if (columns) {
                    p.partially_consumed_tab = to_tab > count;
                    const step = @min(count, to_tab);
                    p.column += step;
                    if (!p.partially_consumed_tab) p.offset += 1;
                    count -= step;
                } else {
                    p.partially_consumed_tab = false;
                    p.column += to_tab;
                    p.offset += 1;
                    count -= 1;
                }
            } else {
                p.partially_consumed_tab = false;
                p.offset += 1;
                p.column += 1;
                count -= 1;
            }
        }
    }

    /// The open blocks the line goes on with: the innermost of them, or
    /// null where the line closed a fenced listing and is done.
    fn checkOpenBlocks(p: *Parser, all_matched: *bool) Error!?*Node {
        var container = p.root;
        const matched = while (container.last) |child| {
            if (!child.open) break true;
            container = child;
            p.findFirstNonspace();
            const goes_on = switch (container.kind) {
                .block_quote => p.blockQuotePrefix(),
                .item => p.itemPrefix(container),
                .code_block => switch (try p.codeBlockPrefix(container)) {
                    .no => false,
                    .yes => true,
                    .closed => return null,
                },
                .heading, .table_row => false,
                .html_block => switch (container.html_type) {
                    1...5 => true,
                    else => !p.blank,
                },
                .paragraph => !p.blank,
                .table => p.tableGoesOn(),
                else => true,
            };
            if (!goes_on) break false;
        } else true;
        all_matched.* = matched;
        return if (matched) container else container.parent.?;
    }

    fn blockQuotePrefix(p: *Parser) bool {
        if (p.indent <= 3 and p.peek(p.first_nonspace) == '>') {
            p.advanceOffset(p.indent + 1, true);
            if (isSpaceOrTab(p.peek(p.offset))) p.advanceOffset(1, true);
            return true;
        }
        return false;
    }

    fn itemPrefix(p: *Parser, item: *Node) bool {
        const needed = item.list.marker_offset + item.list.padding;
        if (p.indent >= needed) {
            p.advanceOffset(needed, true);
            return true;
        }
        if (p.blank and item.first != null) {
            p.advanceOffset(p.first_nonspace - p.offset, false);
            return true;
        }
        return false;
    }

    const Goes = enum { no, yes, closed };

    fn codeBlockPrefix(p: *Parser, block: *Node) Error!Goes {
        if (block.fenced) {
            var matched: usize = 0;
            if (p.indent <= 3 and p.peek(p.first_nonspace) == block.fence_char) matched = closingFence(p.line, p.first_nonspace);
            if (matched >= block.fence_length) {
                p.advanceOffset(matched, false);
                p.current = (try p.finalize(block)).?;
                return .closed;
            }
            var spaces = block.fence_offset;
            while (spaces > 0 and isSpaceOrTab(p.peek(p.offset))) : (spaces -= 1) p.advanceOffset(1, true);
            return .yes;
        }
        if (p.indent >= 4) {
            p.advanceOffset(4, true);
            return .yes;
        }
        if (p.blank) {
            p.advanceOffset(p.first_nonspace - p.offset, false);
            return .yes;
        }
        return .no;
    }

    /// The blocks the line starts, inside `container`.
    fn openNewBlocks(p: *Parser, container: **Node, all_matched: bool) Error!void {
        var maybe_lazy = p.current.kind == .paragraph;
        var kind = container.*.kind;
        while (kind != .code_block and kind != .html_block) {
            p.findFirstNonspace();
            const indented = p.indent >= 4;
            if (!indented and p.peek(p.first_nonspace) == '>') {
                p.advanceOffset(p.first_nonspace + 1 - p.offset, false);
                if (isSpaceOrTab(p.peek(p.offset))) p.advanceOffset(1, true);
                container.* = try p.addChild(container.*, .block_quote);
            } else if (if (!indented) atxHeadingStart(p.line, p.first_nonspace) else null) |matched| {
                var level: u8 = 0;
                var at = p.first_nonspace;
                while (p.peek(at) == '#') : (at += 1) level += 1;
                p.advanceOffset(p.first_nonspace + matched - p.offset, false);
                container.* = try p.addChild(container.*, .heading);
                container.*.level = level;
            } else if (if (!indented) openingFence(p.line, p.first_nonspace) else null) |matched| {
                const fence_offset = p.first_nonspace - p.offset;
                const fence_char = p.peek(p.first_nonspace);
                container.* = try p.addChild(container.*, .code_block);
                container.*.fenced = true;
                container.*.fence_char = fence_char;
                container.*.fence_length = matched;
                container.*.fence_offset = fence_offset;
                p.advanceOffset(p.first_nonspace + matched - p.offset, false);
            } else if (if (!indented) htmlBlockStart(p.line[p.first_nonspace..], kind != .paragraph) else null) |html_type| {
                container.* = try p.addChild(container.*, .html_block);
                container.*.html_type = html_type;
            } else if (if (!indented and kind == .paragraph) setextHeadingLine(p.line, p.first_nonspace) else null) |level| {
                if (try p.resolveReferenceDefinitions(container.*)) {
                    container.*.kind = .heading;
                    container.*.level = level;
                    container.*.setext = true;
                    p.advanceOffset(p.line.len - 1 - p.offset, false);
                }
            } else if (!indented and !(kind == .paragraph and !all_matched) and
                p.thematic_break_kill_pos <= p.first_nonspace and p.thematicBreak(p.first_nonspace))
            {
                container.* = try p.addChild(container.*, .thematic_break);
                p.advanceOffset(p.line.len - 1 - p.offset, false);
            } else if (if (!indented) listMarker(p.line, p.first_nonspace, kind == .paragraph) else null) |found| {
                var data = found.data;
                const matched = found.length;
                p.advanceOffset(p.first_nonspace + matched - p.offset, false);
                const save_tab = p.partially_consumed_tab;
                const save_offset = p.offset;
                const save_column = p.column;
                while (p.column - save_column <= 5 and isSpaceOrTab(p.peek(p.offset))) p.advanceOffset(1, true);
                const spaces = p.column - save_column;
                if (spaces >= 5 or spaces < 1 or isLineEnd(p.peek(p.offset))) {
                    data.padding = matched + 1;
                    p.offset = save_offset;
                    p.column = save_column;
                    p.partially_consumed_tab = save_tab;
                    if (spaces > 0) p.advanceOffset(1, true);
                } else data.padding = matched + spaces;
                data.marker_offset = p.indent;
                if (container.*.kind != .list or !listsMatch(container.*.list, data)) {
                    container.* = try p.addChild(container.*, .list);
                    container.*.list = data;
                }
                container.* = try p.addChild(container.*, .item);
                container.*.list = data;
                // A task's box, right after the marker.
                if (p.options.gfm) {
                    const rest = p.line[p.offset..];
                    if (rest.len >= 4 and rest[0] == '[' and rest[2] == ']' and
                        (rest[3] == ' ' or rest[3] == '\t' or rest[3] == 0x0B or rest[3] == 0x0C))
                    {
                        const mark = rest[1];
                        if (mark == ' ' or mark == 'x' or mark == 'X') {
                            container.*.list.task = if (mark == ' ') .open else .done;
                            p.advanceOffset(3, false);
                        }
                    }
                }
            } else if (indented and !maybe_lazy and !p.blank) {
                p.advanceOffset(4, true);
                container.* = try p.addChild(container.*, .code_block);
            } else if (p.options.gfm and !indented and kind == .paragraph and try p.tableHead(container.*)) {
                // The paragraph is a table now, its last line the head.
            } else if (p.options.gfm and !indented and kind == .table and !p.blank and try p.tableRow(container)) {
                // A row more.
            } else break;

            if (acceptsLines(container.*.kind)) break;
            kind = container.*.kind;
            maybe_lazy = false;
        }
    }

    fn addTextToContainer(p: *Parser, container_in: *Node, last_matched: *Node) Error!void {
        var container = container_in;
        p.findFirstNonspace();
        if (p.blank) {
            if (container.last) |last| last.last_line_blank = true;
        }
        const kind = container.kind;
        container.last_line_blank = p.blank and kind != .block_quote and kind != .heading and
            kind != .thematic_break and !(kind == .code_block and container.fenced) and
            !(kind == .item and container.first == null and container.start_line == p.line_number);
        var up = container;
        while (up.parent) |parent| : (up = parent) parent.last_line_blank = false;

        // A lazy continuation line: the paragraph's though its quotes or
        // items did not go on.
        if (p.current != last_matched and container == last_matched and !p.blank and p.current.kind == .paragraph) {
            try p.addLine(p.current, p.line.len);
            return;
        }
        while (p.current != last_matched) p.current = (try p.finalize(p.current)).?;

        switch (container.kind) {
            .code_block => try p.addLine(container, p.line.len),
            .html_block => {
                try p.addLine(container, p.line.len);
                if (htmlBlockEnds(container.html_type, p.line[@min(p.first_nonspace, p.line.len)..])) {
                    container = (try p.finalize(container)).?;
                }
            },
            else => if (p.blank) {
                // Nothing.
            } else if (acceptsLines(container.kind)) {
                p.advanceOffset(p.first_nonspace - p.offset, false);
                if (container.kind == .heading and !container.setext) {
                    try p.addLine(container, headingEnd(p.line, p.offset));
                } else try p.addLine(container, p.line.len);
            } else {
                container = try p.addChild(container, .paragraph);
                p.advanceOffset(p.first_nonspace - p.offset, false);
                try p.addLine(container, p.line.len);
            },
        }
        p.current = container;
    }

    /// The line from where it has been read to `end` into the block; a
    /// tab used only in part as the spaces left of it.
    fn addLine(p: *Parser, node: *Node, end: usize) Error!void {
        if (p.partially_consumed_tab) {
            p.offset += 1;
            const to_tab = 4 - (p.column % 4);
            try node.content.appendNTimes(p.arena, ' ', to_tab);
        }
        if (end > p.offset) try node.content.appendSlice(p.arena, p.line[p.offset..end]);
    }

    /// A new block of `kind` in `parent`, or in the first block up from it
    /// that may hold it, those passed finished.
    fn addChild(p: *Parser, parent_in: *Node, kind: Kind) Error!*Node {
        var parent = parent_in;
        while (!canContain(parent.kind, kind)) parent = (try p.finalize(parent)).?;
        const child = try p.newNode(kind);
        child.start_line = p.line_number;
        appendChild(parent, child);
        return child;
    }

    /// The block done with: what it is settled. Its parent.
    fn finalize(p: *Parser, block: *Node) Error!?*Node {
        const parent = block.parent;
        block.open = false;
        switch (block.kind) {
            .paragraph => if (!try p.resolveReferenceDefinitions(block)) unlink(block),
            .code_block => {
                if (!block.fenced) {
                    removeTrailingBlankLines(&block.content);
                    try block.content.append(p.arena, '\n');
                    block.literal = block.content.items;
                } else {
                    const text = block.content.items;
                    const end = std.mem.indexOfScalar(u8, text, '\n') orelse text.len;
                    block.title = try p.unescapeBackslashes(std.mem.trim(u8, try p.unescapeEntities(text[0..end]), whitespace));
                    block.literal = text[@min(end + 1, text.len)..];
                }
            },
            .html_block => block.literal = block.content.items,
            .list => block.list.tight = listIsTight(block),
            else => {},
        }
        return parent;
    }

    fn thematicBreak(p: *Parser, at: usize) bool {
        const c = p.peek(at);
        if (c != '*' and c != '_' and c != '-') {
            p.thematic_break_kill_pos = at;
            return false;
        }
        var count: usize = 1;
        var i = at + 1;
        while (i < p.line.len) : (i += 1) {
            const next = p.line[i];
            if (next == c) {
                count += 1;
            } else if (next != ' ' and next != '\t') break;
        }
        if (count >= 3 and i < p.line.len and isLineEnd(p.line[i])) return true;
        p.thematic_break_kill_pos = i;
        return false;
    }

    /// Link reference definitions at the start of a paragraph taken out
    /// of it and kept. Whether text is left.
    fn resolveReferenceDefinitions(p: *Parser, block: *Node) Error!bool {
        const text = block.content.items;
        var at: usize = 0;
        while (at < text.len and text[at] == '[') {
            const used = try p.referenceDefinition(text[at..]);
            if (used == 0) break;
            at += used;
        }
        if (at > 0) {
            std.mem.copyForwards(u8, block.content.items[0 .. text.len - at], text[at..]);
            block.content.shrinkRetainingCapacity(text.len - at);
        }
        return !firstLineBlank(block.content.items);
    }

    /// `[label]: destination "title"` at the start of `text`: kept, the
    /// first of a label winning. The bytes it took, or 0 for none.
    fn referenceDefinition(p: *Parser, text: []const u8) Error!usize {
        var s: Subject = .{ .p = p, .input = text };
        const label = s.linkLabel() orelse return 0;
        if (label.len == 0) return 0;
        if (s.peek() != ':') return 0;
        s.pos += 1;
        s.spaceAndLine();
        const destination = scanLinkUrl(text, s.pos) orelse return 0;
        s.pos += destination.length;
        const before_title = s.pos;
        s.spaceAndLine();
        var title_length: usize = 0;
        if (s.pos != before_title) title_length = scanLinkTitle(text, s.pos);
        var title: []const u8 = "";
        if (title_length > 0) {
            title = text[s.pos..][0..title_length];
            s.pos += title_length;
        } else s.pos = before_title;
        s.skipSpaces();
        if (!s.skipLineEnd()) {
            if (title_length == 0) return 0;
            s.pos = before_title;
            title = "";
            s.skipSpaces();
            if (!s.skipLineEnd()) return 0;
        }
        if (try p.normalizeLabel(label)) |key| {
            const got = try p.refs.getOrPut(p.arena, key);
            // Copied: the paragraph's text is about to move.
            if (!got.found_existing) got.value_ptr.* = .{
                .url = try p.arena.dupe(u8, try p.cleanUrl(destination.text)),
                .title = try p.arena.dupe(u8, try p.cleanTitle(title)),
            };
        }
        return s.pos;
    }

    fn lookup(p: *Parser, label: []const u8) Error!?Ref {
        if (label.len < 1 or label.len > 999) return null;
        const key = (try p.normalizeLabel(label)) orelse return null;
        return p.refs.get(key);
    }

    /// A label as labels are matched: folded, its white space one space,
    /// none at its ends; null for an empty one. ß folds to "ss", as
    /// Unicode's full folding has it.
    fn normalizeLabel(p: *Parser, label: []const u8) Error!?[]const u8 {
        var out: std.ArrayList(u8) = .empty;
        var at: usize = 0;
        var space = false;
        while (at < label.len) {
            if (isSpace(label[at])) {
                space = true;
                at += 1;
                continue;
            }
            if (space and out.items.len > 0) try out.append(p.arena, ' ');
            space = false;
            const char = utf8.next(label, &at);
            if (char == 0xDF or char == 0x1E9E) {
                try out.appendSlice(p.arena, "ss");
                continue;
            }
            var room: [4]u8 = undefined;
            const length = utf8.encode(p.unicode_base.FoldChar(char), &room);
            try out.appendSlice(p.arena, room[0..length]);
        }
        if (out.items.len == 0) return null;
        return out.items;
    }

    fn cleanUrl(p: *Parser, url: []const u8) Error![]const u8 {
        return p.unescapeBackslashes(try p.unescapeEntities(std.mem.trim(u8, url, whitespace)));
    }

    fn cleanTitle(p: *Parser, title: []const u8) Error![]const u8 {
        if (title.len == 0) return "";
        const first = title[0];
        const last = title[title.len - 1];
        const inner = if (title.len >= 2 and ((first == '\'' and last == '\'') or (first == '(' and last == ')') or (first == '"' and last == '"')))
            title[1 .. title.len - 1]
        else
            title;
        return p.unescapeBackslashes(try p.unescapeEntities(inner));
    }

    /// `text` with its entity and character references read.
    fn unescapeEntities(p: *Parser, text: []const u8) Error![]const u8 {
        if (std.mem.indexOfScalar(u8, text, '&') == null) return text;
        var out: std.ArrayList(u8) = .empty;
        var at: usize = 0;
        while (at < text.len) {
            if (text[at] == '&') {
                var room: [8]u8 = undefined;
                if (decodeEntity(text[at + 1 ..], &room)) |found| {
                    try out.appendSlice(p.arena, found.text);
                    at += 1 + found.length;
                    continue;
                }
            }
            try out.append(p.arena, text[at]);
            at += 1;
        }
        return out.items;
    }

    /// `text` without the backslashes before ASCII punctuation.
    fn unescapeBackslashes(p: *Parser, text: []const u8) Error![]const u8 {
        if (std.mem.indexOfScalar(u8, text, '\\') == null) return text;
        var out: std.ArrayList(u8) = .empty;
        var at: usize = 0;
        while (at < text.len) : (at += 1) {
            if (text[at] == '\\' and at + 1 < text.len and isPunct(text[at + 1])) at += 1;
            try out.append(p.arena, text[at]);
        }
        return out.items;
    }

    // --- tables (gfm) ---

    /// Whether the line goes on with the table under the cursor: any line
    /// that is a row of at least one cell.
    fn tableGoesOn(p: *Parser) bool {
        const row = splitRow(p.line[@min(p.first_nonspace, p.line.len)..]) orelse return false;
        return row.count > 0;
    }

    /// The paragraph as a table, its last line the head, where the line
    /// is a row of delimiters with as many cells as that line.
    fn tableHead(p: *Parser, paragraph: *Node) Error!bool {
        if (paragraph.visited) return false;
        const line = p.line[p.first_nonspace..];
        if (!isDelimiterRow(line)) return false;
        const delimiters = try splitRowAlloc(p.arena, line) orelse return false;
        const head = try splitRowAlloc(p.arena, paragraph.content.items) orelse {
            paragraph.visited = true;
            return false;
        };
        if (head.cells.len != delimiters.cells.len) {
            paragraph.visited = true;
            return false;
        }
        // The lines before the head are a paragraph of their own.
        if (head.paragraph_offset > 0) {
            const before = try p.newNode(.paragraph);
            before.open = false;
            const text = std.mem.trim(u8, try unescapePipes(p.arena, paragraph.content.items[0..head.paragraph_offset]), whitespace);
            try before.content.appendSlice(p.arena, text);
            insertBefore(paragraph, before);
            if (!try p.resolveReferenceDefinitions(before)) unlink(before);
        }
        paragraph.kind = .table;
        const aligns = try p.arena.alloc(Align, delimiters.cells.len);
        for (delimiters.cells, aligns) |cell, *alignment| {
            const left = cell.len > 0 and cell[0] == ':';
            const right = cell.len > 0 and cell[cell.len - 1] == ':';
            alignment.* = if (left and right) .center else if (left) .left else if (right) .right else .none;
        }
        paragraph.aligns = aligns;
        paragraph.rows = 1;
        paragraph.given_cells = head.cells.len;
        const row = try p.newNode(.table_row);
        row.header = true;
        appendChild(paragraph, row);
        for (head.cells, 0..) |text, i| {
            const cell = try p.newNode(.table_cell);
            cell.column = i;
            try cell.content.appendSlice(p.arena, text);
            appendChild(row, cell);
        }
        p.advanceOffset(p.line.len - 1 - p.offset, false);
        return true;
    }

    /// A row more of the table: as many cells as it has columns, those
    /// missing empty, those past them left out.
    fn tableRow(p: *Parser, table: **Node) Error!bool {
        if (table.*.aligns.len * table.*.rows - table.*.given_cells > most_filled_cells) return false;
        const found = try splitRowAlloc(p.arena, p.line[p.first_nonspace..]) orelse return false;
        table.*.rows += 1;
        table.*.given_cells += @min(found.cells.len, table.*.aligns.len);
        const row = try p.addChild(table.*, .table_row);
        for (0..table.*.aligns.len) |i| {
            const cell = try p.newNode(.table_cell);
            cell.column = i;
            if (i < found.cells.len) try cell.content.appendSlice(p.arena, found.cells[i]);
            appendChild(row, cell);
        }
        p.advanceOffset(p.line.len - 1 - p.offset, false);
        table.* = row;
        return true;
    }

    // --- after the last line ---

    fn finish(p: *Parser) Error!void {
        while (p.current != p.root) p.current = (try p.finalize(p.current)).?;
        _ = try p.finalize(p.root);
        var at: ?*Node = p.root;
        while (at) |node| {
            if (node.kind == .paragraph or node.kind == .heading or node.kind == .table_cell) try p.parseInlines(node);
            at = nextInTree(node, p.root, holdsBlocks(node.kind));
        }
        if (p.options.gfm) try p.linkEmailAddresses();
    }

    fn parseInlines(p: *Parser, block: *Node) Error!void {
        const text = std.mem.trimEnd(u8, block.content.items, whitespace);
        var s: Subject = .{ .p = p, .input = text };
        while (s.pos < s.input.len) try s.parseInline(block);
        try s.processEmphasis(0);
    }

    /// E-mail addresses in plain text as links (gfm), as cmark-gfm finds
    /// them after everything else: in the text of a block, not in a link.
    fn linkEmailAddresses(p: *Parser) Error!void {
        var at: ?*Node = p.root;
        while (at) |node| {
            if (node.first != null and !holdsBlocks(node.kind)) try p.consolidateText(node);
            if (node.kind == .link) {
                at = nextInTree(node, p.root, false);
                continue;
            }
            if (node.kind == .text) {
                const last = try p.emailsIn(node);
                at = nextInTree(last, p.root, false);
                continue;
            }
            at = nextInTree(node, p.root, true);
        }
    }

    /// Runs of text beside each other under `parent` as one text.
    fn consolidateText(p: *Parser, parent: *Node) Error!void {
        var at = parent.first;
        while (at) |node| {
            if (node.kind == .text and node.next != null and node.next.?.kind == .text) {
                var joined: std.ArrayList(u8) = .empty;
                try joined.appendSlice(p.arena, node.literal);
                while (node.next) |next| {
                    if (next.kind != .text) break;
                    try joined.appendSlice(p.arena, next.literal);
                    unlink(next);
                }
                node.literal = joined.items;
            }
            at = node.next;
        }
    }

    /// The e-mail addresses in a text made links, as cmark-gfm's
    /// `postprocess_text` finds them. The last node the text became.
    fn emailsIn(p: *Parser, text_node: *Node) Error!*Node {
        var node = text_node;
        const data = node.literal;
        var start: usize = 0;
        var offset: usize = 0;
        outer: while (true) {
            if (start + offset >= data.len) break;
            const at_sign = std.mem.indexOfScalarPos(u8, data, start + offset, '@') orelse break;
            var max_rewind = at_sign - (start + offset);
            var auto_mailto = true;
            var is_xmpp = false;
            found_at: while (true) {
                const base = start + offset + max_rewind;
                var rewind: usize = 0;
                while (rewind < max_rewind) : (rewind += 1) {
                    const c = data[base - rewind - 1];
                    if (isAlnum(c)) continue;
                    if (c == '.' or c == '+' or c == '-' or c == '_') continue;
                    if (c == ':') {
                        if (validProtocol("mailto:", data, base, rewind, max_rewind)) {
                            auto_mailto = false;
                            continue;
                        }
                        if (validProtocol("xmpp:", data, base, rewind, max_rewind)) {
                            auto_mailto = false;
                            is_xmpp = true;
                            continue;
                        }
                    }
                    break;
                }
                if (rewind == 0) {
                    offset += max_rewind + 1;
                    continue :outer;
                }
                var link_end: usize = 1;
                var dots: usize = 0;
                while (base + link_end < data.len) : (link_end += 1) {
                    const c = data[base + link_end];
                    if (isAlnum(c)) continue;
                    if (c == '@') {
                        offset += max_rewind + 1;
                        max_rewind = link_end - 1;
                        continue :found_at;
                    } else if (c == '.' and base + link_end + 1 < data.len and isAlnum(data[base + link_end + 1])) {
                        dots += 1;
                    } else if (c == '/' and is_xmpp) {
                        continue;
                    } else if (c != '-' and c != '_') break;
                }
                const last = data[base + link_end - 1];
                if (link_end < 2 or dots == 0 or (!isAlpha(last) and last != '.')) {
                    offset += max_rewind + link_end;
                    continue :outer;
                }
                link_end = autolinkDelim(data[base..], link_end);
                if (link_end == 0) {
                    offset += max_rewind + 1;
                    continue :outer;
                }
                const from = base - rewind;
                const to = base + link_end;
                const link = try p.newNode(.link);
                link.literal = if (auto_mailto) try std.mem.concat(p.arena, u8, &.{ "mailto:", data[from..to] }) else data[from..to];
                const shown = try p.newNode(.text);
                shown.literal = data[from..to];
                appendChild(link, shown);
                insertAfter(node, link);
                const after = try p.newNode(.text);
                after.literal = data[to..];
                insertAfter(link, after);
                node.literal = data[start..from];
                node = after;
                start = to;
                offset = 0;
                continue :outer;
            }
        }
        return node;
    }
};

fn validProtocol(protocol: []const u8, data: []const u8, base: usize, rewind: usize, max_rewind: usize) bool {
    const length = protocol.len;
    if (length > max_rewind - rewind) return false;
    const from = base - rewind - length;
    if (!std.mem.eql(u8, data[from..][0..length], protocol)) return false;
    if (length == max_rewind - rewind) return true;
    return !isAlnum(data[from - 1]);
}

fn firstLineBlank(text: []const u8) bool {
    for (text) |c| switch (c) {
        '\r', '\n' => return true,
        ' ', '\t' => {},
        else => return false,
    };
    return true;
}

fn removeTrailingBlankLines(content: *std.ArrayList(u8)) void {
    const text = content.items;
    var i = text.len;
    while (i > 0) : (i -= 1) {
        const c = text[i - 1];
        if (c != ' ' and c != '\t' and !isLineEnd(c)) break;
    }
    if (i == 0) {
        content.clearRetainingCapacity();
        return;
    }
    // Cut at the end of the last line with text.
    var at = i - 1;
    while (at < text.len) : (at += 1) {
        if (isLineEnd(text[at])) {
            content.shrinkRetainingCapacity(at);
            return;
        }
    }
}

fn listsMatch(list: ListData, item: ListData) bool {
    return list.ordered == item.ordered and list.delimiter == item.delimiter and list.bullet == item.bullet;
}

/// Whether a list is tight: no blank line between two of its items, nor
/// between two blocks of one.
fn listIsTight(list: *Node) bool {
    var item = list.first;
    while (item) |it| : (item = it.next) {
        if (it.last_line_blank and it.next != null) return false;
        var sub = it.first;
        while (sub) |s| : (sub = s.next) {
            if ((it.next != null or s.next != null) and endsWithBlankLine(s)) return false;
        }
    }
    return true;
}

/// Whether a block ends with a blank line, its last list's last item's
/// last block - as cmark answers it, once a block.
fn endsWithBlankLine(start: *Node) bool {
    var node = start;
    while (true) {
        if (node.last_line_checked) return node.last_line_blank;
        node.last_line_checked = true;
        if ((node.kind == .list or node.kind == .item) and node.last != null) {
            node = node.last.?;
            continue;
        }
        return node.last_line_blank;
    }
}

/// `#` to `######` and a space, a tab or the line's end: the bytes up to
/// the heading's text.
fn atxHeadingStart(line: []const u8, at: usize) ?usize {
    var i = at;
    while (i < line.len and line[i] == '#') i += 1;
    const hashes = i - at;
    if (hashes == 0 or hashes > 6 or i >= line.len) return null;
    if (isLineEnd(line[i])) return hashes + 1;
    if (!isSpaceOrTab(line[i])) return null;
    while (i < line.len and isSpaceOrTab(line[i])) i += 1;
    return i - at;
}

/// Where a heading's text ends: before its closing `#`s, and the spaces
/// round them.
fn headingEnd(line: []const u8, from: usize) usize {
    var end = line.len;
    while (end > from and isSpace(line[end - 1])) end -= 1;
    var hashes = end;
    while (hashes > from and line[hashes - 1] == '#') hashes -= 1;
    if (hashes == end) return end;
    if (hashes == from) return from;
    if (!isSpaceOrTab(line[hashes - 1])) return end;
    end = hashes;
    while (end > from and isSpace(line[end - 1])) end -= 1;
    return end;
}

/// Three or more backticks or tildes - backticks with none in what
/// follows -: how many.
fn openingFence(line: []const u8, at: usize) ?usize {
    if (at >= line.len) return null;
    const c = line[at];
    if (c != '`' and c != '~') return null;
    var i = at;
    while (i < line.len and line[i] == c) i += 1;
    const count = i - at;
    if (count < 3) return null;
    if (c == '`' and std.mem.indexOfScalar(u8, line[i..], '`') != null) return null;
    return count;
}

/// A fence that closes: its characters, then spaces and tabs only.
fn closingFence(line: []const u8, at: usize) usize {
    const c = line[at];
    var i = at;
    while (i < line.len and line[i] == c) i += 1;
    const count = i - at;
    if (count < 3) return 0;
    while (i < line.len and isSpaceOrTab(line[i])) i += 1;
    if (i < line.len and !isLineEnd(line[i])) return 0;
    return count;
}

/// `=`s or `-`s alone on the line: level 1 or 2.
fn setextHeadingLine(line: []const u8, at: usize) ?u8 {
    if (at >= line.len) return null;
    const c = line[at];
    if (c != '=' and c != '-') return null;
    var i = at;
    while (i < line.len and line[i] == c) i += 1;
    while (i < line.len and isSpaceOrTab(line[i])) i += 1;
    if (i >= line.len or !isLineEnd(line[i])) return null;
    return if (c == '=') 1 else 2;
}

const Marker = struct { data: ListData, length: usize };

/// A list item's marker: `-`, `+` or `*`, or up to nine digits and `.`
/// or `)`, and white space after it. One that would interrupt a
/// paragraph must have text after it and, numbered, start at 1.
fn listMarker(line: []const u8, at: usize, interrupts_paragraph: bool) ?Marker {
    var i = at;
    if (i >= line.len) return null;
    const c = line[i];
    var data: ListData = .{};
    if (c == '*' or c == '-' or c == '+') {
        i += 1;
        if (i >= line.len or !isSpace(line[i])) return null;
        data.bullet = c;
    } else if (isDigit(c)) {
        var start: u32 = 0;
        var digits: usize = 0;
        while (digits < 9 and i < line.len and isDigit(line[i])) : (i += 1) {
            start = start * 10 + (line[i] - '0');
            digits += 1;
        }
        if (interrupts_paragraph and start != 1) return null;
        if (i >= line.len or (line[i] != '.' and line[i] != ')')) return null;
        data.ordered = true;
        data.delimiter = line[i];
        data.start = start;
        i += 1;
        if (i >= line.len or !isSpace(line[i])) return null;
    } else return null;
    if (interrupts_paragraph) {
        var j = i;
        while (j < line.len and isSpaceOrTab(line[j])) j += 1;
        if (j >= line.len or isLineEnd(line[j])) return null;
    }
    return .{ .data = data, .length = i - at };
}

/// The names that start a block of raw HTML of the sixth kind.
const block_tags = [_][]const u8{
    "address", "article",  "aside",   "base",     "basefont", "blockquote", "body",
    "caption", "center",   "col",     "colgroup", "dd",       "details",    "dialog",
    "dir",     "div",      "dl",      "dt",       "fieldset", "figcaption", "figure",
    "footer",  "form",     "frame",   "frameset", "h1",       "h2",         "h3",
    "h4",      "h5",       "h6",      "head",     "header",   "hr",         "html",
    "iframe",  "legend",   "li",      "link",     "main",     "menu",       "menuitem",
    "nav",     "noframes", "ol",      "optgroup", "option",   "p",          "param",
    "search",  "section",  "summary", "table",    "tbody",    "td",         "tfoot",
    "th",      "thead",    "title",   "tr",       "track",    "ul",
};

const raw_tags = [_][]const u8{ "pre", "script", "style", "textarea" };

/// The kind of raw HTML block the text starts, 1 to 7; the seventh, a
/// tag alone on its line, only where `seventh`.
fn htmlBlockStart(text: []const u8, seventh: bool) ?u8 {
    if (text.len < 2 or text[0] != '<') return null;
    const rest = text[1..];
    for (raw_tags) |name| {
        if (startsWithIgnoringCase(rest, name)) {
            const after = rest[name.len..];
            if (after.len == 0 or after[0] == ' ' or after[0] == '\t' or after[0] == '>' or isLineEnd(after[0])) return 1;
        }
    }
    if (std.mem.startsWith(u8, rest, "!--")) return 2;
    if (rest[0] == '?') return 3;
    if (rest.len >= 2 and rest[0] == '!' and isAlpha(rest[1])) return 4;
    if (std.mem.startsWith(u8, rest, "![CDATA[")) return 5;
    const name_from: usize = if (rest[0] == '/') 1 else 0;
    var name_end = name_from;
    while (name_end < rest.len and isAlnum(rest[name_end])) name_end += 1;
    const name = rest[name_from..name_end];
    if (name.len > 0) {
        for (block_tags) |tag| {
            if (!std.ascii.eqlIgnoreCase(name, tag)) continue;
            const after = rest[name_end..];
            if (after.len == 0 or isSpaceOrTab(after[0]) or isLineEnd(after[0]) or after[0] == '>' or
                std.mem.startsWith(u8, after, "/>")) return 6;
        }
    }
    if (!seventh) return null;
    const end = (if (rest[0] == '/') scanClosingTag(rest) else scanOpenTag(rest)) orelse return null;
    if (rest[0] != '/') {
        var tag_end: usize = 0;
        while (tag_end < rest.len and (isAlnum(rest[tag_end]) or rest[tag_end] == '-')) tag_end += 1;
        for (raw_tags) |raw| {
            if (std.ascii.eqlIgnoreCase(rest[0..tag_end], raw)) return null;
        }
    }
    var i = end;
    while (i < rest.len and isSpaceOrTab(rest[i])) i += 1;
    if (i < rest.len and !isLineEnd(rest[i])) return null;
    return 7;
}

/// Whether a line ends a raw HTML block of the kind.
fn htmlBlockEnds(kind: u8, line: []const u8) bool {
    switch (kind) {
        1 => {
            var at: usize = 0;
            while (std.mem.indexOfPos(u8, line, at, "</")) |found| : (at = found + 2) {
                const rest = line[found + 2 ..];
                for (raw_tags) |name| {
                    if (startsWithIgnoringCase(rest, name) and rest.len > name.len and rest[name.len] == '>') return true;
                }
            }
            return false;
        },
        2 => return std.mem.indexOf(u8, line, "-->") != null,
        3 => return std.mem.indexOf(u8, line, "?>") != null,
        4 => return std.mem.indexOfScalar(u8, line, '>') != null,
        5 => return std.mem.indexOf(u8, line, "]]>") != null,
        else => return false,
    }
}

// --- tags --------------------------------------------------------------------

fn isTagNameChar(c: u8) bool {
    return isAlnum(c) or c == '-';
}

/// HTML's white space in a tag: spaces, tabs, line ends.
fn skipTagSpace(text: []const u8, from: usize) usize {
    var i = from;
    while (i < text.len and isSpace(text[i])) i += 1;
    return i;
}

/// An open tag at the start of `text` (after its `<`): the bytes it
/// takes up to and with its `>`.
fn scanOpenTag(text: []const u8) ?usize {
    if (text.len == 0 or !isAlpha(text[0])) return null;
    var i: usize = 1;
    while (i < text.len and isTagNameChar(text[i])) i += 1;
    while (true) {
        const spaced = skipTagSpace(text, i);
        if (spaced >= text.len) return null;
        if (text[spaced] == '>') return spaced + 1;
        if (text[spaced] == '/') {
            if (spaced + 1 < text.len and text[spaced + 1] == '>') return spaced + 2;
            return null;
        }
        // An attribute, after white space.
        if (spaced == i) return null;
        const c = text[spaced];
        if (!(isAlpha(c) or c == '_' or c == ':')) return null;
        i = spaced + 1;
        while (i < text.len and (isAlnum(text[i]) or text[i] == '_' or text[i] == '.' or text[i] == ':' or text[i] == '-')) i += 1;
        // Its value.
        const before_equals = skipTagSpace(text, i);
        if (before_equals < text.len and text[before_equals] == '=') {
            var v = skipTagSpace(text, before_equals + 1);
            if (v >= text.len) return null;
            const quote = text[v];
            if (quote == '"' or quote == '\'') {
                const close = std.mem.indexOfScalarPos(u8, text, v + 1, quote) orelse return null;
                i = close + 1;
            } else {
                const from = v;
                while (v < text.len) : (v += 1) {
                    const u = text[v];
                    if (isSpace(u) or u == '"' or u == '\'' or u == '=' or u == '<' or u == '>' or u == '`') break;
                }
                if (v == from) return null;
                i = v;
            }
        }
    }
}

/// A closing tag at the start of `text` (after its `<`, from its `/`).
fn scanClosingTag(text: []const u8) ?usize {
    if (text.len < 2 or text[0] != '/' or !isAlpha(text[1])) return null;
    var i: usize = 2;
    while (i < text.len and isTagNameChar(text[i])) i += 1;
    i = skipTagSpace(text, i);
    if (i < text.len and text[i] == '>') return i + 1;
    return null;
}

/// A URI in angle brackets, after the `<`: its scheme, `:`, no white
/// space nor angle brackets. The bytes with the `>`.
fn scanAutolinkUri(text: []const u8) ?usize {
    if (text.len == 0 or !isAlpha(text[0])) return null;
    var i: usize = 1;
    while (i < text.len and (isAlnum(text[i]) or text[i] == '+' or text[i] == '.' or text[i] == '-')) i += 1;
    if (i < 2 or i > 32 or i >= text.len or text[i] != ':') return null;
    i += 1;
    while (i < text.len) : (i += 1) {
        const c = text[i];
        if (c == '>') return i + 1;
        if (c <= 0x20 or c == '<') return null;
    }
    return null;
}

/// An e-mail address in angle brackets, after the `<`, as HTML's
/// `type=email` takes one. The bytes with the `>`.
fn scanAutolinkEmail(text: []const u8) ?usize {
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        const c = text[i];
        if (isAlnum(c) or std.mem.indexOfScalar(u8, ".!#$%&'*+/=?^_`{|}~-", c) != null) continue;
        break;
    }
    if (i == 0 or i >= text.len or text[i] != '@') return null;
    i += 1;
    while (true) {
        // A label: a letter or digit, up to 61 more with `-`, ending in a
        // letter or digit.
        if (i >= text.len or !isAlnum(text[i])) return null;
        const label_start = i;
        i += 1;
        while (i < text.len and (isAlnum(text[i]) or text[i] == '-')) i += 1;
        if (text[i - 1] == '-' or i - label_start > 63) return null;
        if (i >= text.len) return null;
        if (text[i] == '>') return i + 1;
        if (text[i] != '.') return null;
        i += 1;
    }
}

// --- references and links ------------------------------------------------------

const Entity = struct { length: usize, text: []const u8 };

/// An entity or character reference after a `&`: the bytes it takes, and
/// what it stands for as UTF-8 in `room`.
fn decodeEntity(text: []const u8, room: *[8]u8) ?Entity {
    if (text.len >= 3 and text[0] == '#') {
        var code: u32 = 0;
        var i: usize = 1;
        var digits: usize = 0;
        var most: usize = 7;
        if (isDigit(text[1])) {
            while (i < text.len and isDigit(text[i])) : (i += 1) {
                code = @min(code * 10 + (text[i] - '0'), 0x110000);
            }
            digits = i - 1;
        } else if (text[1] == 'x' or text[1] == 'X') {
            i = 2;
            while (i < text.len and std.ascii.isHex(text[i])) : (i += 1) {
                code = @min(code * 16 + (std.fmt.charToDigit(text[i], 16) catch unreachable), 0x110000);
            }
            digits = i - 2;
            most = 6;
        }
        if (digits >= 1 and digits <= most and i < text.len and text[i] == ';') {
            if (code == 0 or (code >= 0xD800 and code < 0xE000) or code >= 0x110000) code = 0xFFFD;
            const length = utf8.encode(code, room[0..4]);
            return .{ .length = i + 1, .text = room[0..length] };
        }
        return null;
    }
    var i: usize = 2;
    while (i < text.len and i < 32) : (i += 1) {
        if (text[i] == ' ') return null;
        if (text[i] == ';') {
            const found = entities.exact(text[0 .. i + 1]) orelse return null;
            var length = utf8.encode(found.first, room[0..4]);
            if (found.second != 0) length += utf8.encode(found.second, room[length..][0..4]);
            return .{ .length = i + 1, .text = room[0..length] };
        }
    }
    return null;
}

const Destination = struct { length: usize, text: []const u8 };

/// A link destination at `at`: in angle brackets, or without white space
/// and with its parentheses balanced. The bytes it takes and what is in
/// it.
fn scanLinkUrl(input: []const u8, at: usize) ?Destination {
    var i = at;
    if (i < input.len and input[i] == '<') {
        i += 1;
        while (i < input.len) {
            const c = input[i];
            if (c == '>') return .{ .length = i + 1 - at, .text = input[at + 1 .. i] };
            if (c == '\n' or c == '<') return null;
            i += if (c == '\\') 2 else 1;
        }
        return null;
    }
    var depth: usize = 0;
    while (i < input.len) {
        const c = input[i];
        if (c == '\\' and i + 1 < input.len and isPunct(input[i + 1])) {
            i += 2;
        } else if (c == '(') {
            depth += 1;
            i += 1;
            if (depth > 32) return null;
        } else if (c == ')') {
            if (depth == 0) break;
            depth -= 1;
            i += 1;
        } else if (isSpace(c) or c < 0x20 or c == 0x7F) {
            if (i == at) return null;
            break;
        } else i += 1;
    }
    if (i >= input.len or depth != 0) return null;
    return .{ .length = i - at, .text = input[at..i] };
}

/// A link title at `at`: in double quotes, single quotes or parentheses,
/// the same unescaped not inside. The bytes it takes, or 0.
fn scanLinkTitle(input: []const u8, at: usize) usize {
    if (at >= input.len) return 0;
    const open = input[at];
    const close: u8 = switch (open) {
        '"' => '"',
        '\'' => '\'',
        '(' => ')',
        else => return 0,
    };
    var i = at + 1;
    while (i < input.len) : (i += 1) {
        const c = input[i];
        if (c == '\\' and i + 1 < input.len) {
            i += 1;
            continue;
        }
        if (c == close) return i + 1 - at;
        if (open == '(' and c == '(') return 0;
    }
    return 0;
}

/// Spaces, tabs and line ends from `at`: how many.
fn spaceChars(input: []const u8, at: usize) usize {
    var i = at;
    while (i < input.len and isSpace(input[i])) i += 1;
    return i - at;
}

/// `text` with `\|` as `|`: a table's cells are split at the others.
fn unescapePipes(arena: Allocator, text: []const u8) Error![]const u8 {
    if (std.mem.indexOf(u8, text, "\\|") == null) return text;
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        if (text[i] == '\\' and i + 1 < text.len and text[i + 1] == '|') i += 1;
        try out.append(arena, text[i]);
    }
    return out.items;
}

// --- tables -------------------------------------------------------------------

/// A row of delimiters: `|`s between cells of `-`s, each with a `:` at
/// either end or both, spaces round them.
fn isDelimiterRow(line: []const u8) bool {
    var i: usize = 0;
    const isSpaceChar = struct {
        fn f(c: u8) bool {
            return c == ' ' or c == '\t' or c == 0x0B or c == 0x0C;
        }
    }.f;
    if (i < line.len and line[i] == '|') i += 1;
    var cells: usize = 0;
    while (true) {
        // A marker: spaces, `:`?, `-`+, `:`?, spaces.
        var j = i;
        while (j < line.len and isSpaceChar(line[j])) j += 1;
        if (j < line.len and line[j] == ':') j += 1;
        const dashes = j;
        while (j < line.len and line[j] == '-') j += 1;
        if (j == dashes) break;
        if (j < line.len and line[j] == ':') j += 1;
        while (j < line.len and isSpaceChar(line[j])) j += 1;
        cells += 1;
        i = j;
        if (i < line.len and line[i] == '|') {
            i += 1;
            continue;
        }
        break;
    }
    if (cells == 0) return false;
    while (i < line.len and isSpaceChar(line[i])) i += 1;
    if (i < line.len and line[i] == '\r') i += 1;
    return i < line.len and line[i] == '\n';
}

const Cell = []const u8;

const Row = struct {
    cells: []const Cell,
    /// Where the row's line starts, where lines came before it.
    paragraph_offset: usize = 0,
};

const RowCount = struct { count: usize };

/// The cells of a row, as cmark-gfm splits it: at unescaped `|`s, a
/// leading and a trailing one dropped, each cell trimmed with its `\|`s
/// unescaped. Of text of several lines, the last line's; null where it
/// is no row - no cell, or more than the text after its line.
fn splitRowAlloc(arena: Allocator, text: []const u8) Error!?Row {
    var cells: std.ArrayList(Cell) = .empty;
    var row: Row = .{ .cells = &.{} };
    var offset = cellEnd(text, 0);
    var more = true;
    while (offset < text.len and more) {
        const cell_length = cellLength(text, offset);
        const pipe_length = cellEnd(text, offset + cell_length);
        if (cell_length > 0 or pipe_length > 0) {
            const raw = try unescapePipes(arena, text[offset..][0..cell_length]);
            try cells.append(arena, std.mem.trim(u8, raw, whitespace));
        }
        offset += cell_length + pipe_length;
        if (pipe_length > 0) {
            more = true;
        } else {
            const end = rowEnd(text, offset);
            offset += end;
            if (end > 0 and offset != text.len) {
                row.paragraph_offset = offset;
                cells.clearRetainingCapacity();
                offset += cellEnd(text, offset);
                more = true;
            } else more = false;
        }
    }
    if (offset != text.len or cells.items.len == 0) return null;
    row.cells = cells.items;
    return row;
}

/// `splitRowAlloc`'s count of cells with no room taken: how many, and
/// whether there is a row at all.
fn splitRow(text: []const u8) ?RowCount {
    var count: usize = 0;
    var offset = cellEnd(text, 0);
    var more = true;
    while (offset < text.len and more) {
        const cell_length = cellLength(text, offset);
        const pipe_length = cellEnd(text, offset + cell_length);
        if (cell_length > 0 or pipe_length > 0) count += 1;
        offset += cell_length + pipe_length;
        if (pipe_length > 0) {
            more = true;
        } else {
            const end = rowEnd(text, offset);
            offset += end;
            if (end > 0 and offset != text.len) {
                count = 0;
                offset += cellEnd(text, offset);
                more = true;
            } else more = false;
        }
    }
    if (offset != text.len or count == 0) return null;
    return .{ .count = count };
}

/// A cell's text from `at`: escaped characters, or anything but `|` and
/// a line's end.
fn cellLength(text: []const u8, at: usize) usize {
    var i = at;
    while (i < text.len) {
        const c = text[i];
        if (c == '\\' and i + 1 < text.len and isPunct(text[i + 1])) {
            i += 2;
            continue;
        }
        if (c == '|' or c == '\r' or c == '\n') break;
        i += 1;
    }
    return i - at;
}

/// A `|` and the spaces after it, from `at`: the bytes, or 0.
fn cellEnd(text: []const u8, at: usize) usize {
    if (at >= text.len or text[at] != '|') return 0;
    var i = at + 1;
    while (i < text.len and (text[i] == ' ' or text[i] == '\t' or text[i] == 0x0B or text[i] == 0x0C)) i += 1;
    return i - at;
}

/// Spaces and a line's end, from `at`: the bytes, or 0.
fn rowEnd(text: []const u8, at: usize) usize {
    var i = at;
    while (i < text.len and (text[i] == ' ' or text[i] == '\t' or text[i] == 0x0B or text[i] == 0x0C)) i += 1;
    if (i < text.len and text[i] == '\r') i += 1;
    if (i < text.len and text[i] == '\n') return i + 1 - at;
    return 0;
}

// --- inlines ------------------------------------------------------------------

const Delimiter = struct {
    prev: ?*Delimiter = null,
    next: ?*Delimiter = null,
    /// The text node the run is.
    node: *Node,
    /// Where in the text the run ends.
    position: usize,
    char: u8,
    /// The run's length as it was found.
    length: usize,
    can_open: bool,
    can_close: bool,
};

const Bracket = struct {
    prev: ?*Bracket,
    node: *Node,
    /// Where in the text the link text starts.
    position: usize,
    image: bool,
    /// Another bracket opened after it.
    bracket_after: bool = false,
};

const Flank = struct {
    count: usize,
    can_open: bool,
    can_close: bool,
    left: bool,
    right: bool,
};

const Subject = struct {
    p: *Parser,
    input: []const u8,
    pos: usize = 0,
    last_delim: ?*Delimiter = null,
    last_bracket: ?*Bracket = null,
    no_link_openers: bool = true,
    backticks_cleared: bool = false,
    scanned_for_backticks: bool = false,
    /// A comment, a processing instruction, a declaration or a CDATA
    /// section looked for to its end and not found: none later is.
    no_comment_end: bool = false,
    no_pi_end: bool = false,
    no_declaration_end: bool = false,
    no_cdata_end: bool = false,

    fn peek(s: *const Subject) u8 {
        return if (s.pos < s.input.len) s.input[s.pos] else 0;
    }

    fn text(s: *Subject, literal: []const u8) Error!*Node {
        const node = try s.p.newNode(.text);
        node.literal = literal;
        return node;
    }

    fn skipSpaces(s: *Subject) void {
        while (s.pos < s.input.len and isSpaceOrTab(s.input[s.pos])) s.pos += 1;
    }

    fn skipLineEnd(s: *Subject) bool {
        var seen = false;
        if (s.peek() == '\r') {
            s.pos += 1;
            seen = true;
        }
        if (s.peek() == '\n') {
            s.pos += 1;
            seen = true;
        }
        return seen or s.pos >= s.input.len;
    }

    /// Spaces, then a line's end and spaces after it.
    fn spaceAndLine(s: *Subject) void {
        s.skipSpaces();
        if (s.skipLineEnd()) s.skipSpaces();
    }

    fn special(s: *const Subject, c: u8) bool {
        return switch (c) {
            '\n', '\\', '`', '&', '_', '*', '[', ']', '<', '!' => true,
            '~', ':', 'w' => s.p.options.gfm,
            else => false,
        };
    }

    fn parseInline(s: *Subject, parent: *Node) Error!void {
        const gfm = s.p.options.gfm;
        const node: ?*Node = switch (s.input[s.pos]) {
            '\n' => try s.newline(),
            '`' => try s.codeSpan(),
            '\\' => try s.backslash(),
            '&' => try s.entity(),
            '<' => try s.pointyBrace(),
            '*', '_' => try s.delimiterRun(s.input[s.pos]),
            '~' => if (gfm) try s.delimiterRun('~') else try s.plain(),
            '[' => blk: {
                s.pos += 1;
                const node = try s.text("[");
                try s.pushBracket(false, node);
                break :blk node;
            },
            ']' => try s.closeBracket(),
            '!' => blk: {
                s.pos += 1;
                if (s.peek() == '[') {
                    s.pos += 1;
                    const node = try s.text("![");
                    try s.pushBracket(true, node);
                    break :blk node;
                }
                break :blk try s.text("!");
            },
            ':' => if (gfm and s.last_bracket == null) (try s.urlAutolink(parent)) orelse try s.plain() else try s.plain(),
            'w' => if (gfm and s.last_bracket == null) (try s.wwwAutolink()) orelse try s.plain() else try s.plain(),
            else => try s.plain(),
        };
        if (node) |it| appendChild(parent, it);
    }

    /// Text up to the next character that may start something; the
    /// spaces before a line's end left out.
    fn plain(s: *Subject) Error!*Node {
        const from = s.pos;
        var end = s.pos + 1;
        while (end < s.input.len and !s.special(s.input[end])) end += 1;
        s.pos = end;
        var literal = s.input[from..end];
        if (end < s.input.len and s.input[end] == '\n') literal = std.mem.trimEnd(u8, literal, whitespace);
        return s.text(literal);
    }

    fn newline(s: *Subject) Error!*Node {
        const at = s.pos;
        s.pos += 1;
        s.skipSpaces();
        const hard = at > 1 and s.input[at - 1] == ' ' and s.input[at - 2] == ' ';
        return s.p.newNode(if (hard) .linebreak else .softbreak);
    }

    fn backslash(s: *Subject) Error!*Node {
        s.pos += 1;
        const c = s.peek();
        if (isPunct(c)) {
            s.pos += 1;
            return s.text(s.input[s.pos - 1 .. s.pos]);
        }
        if (s.pos < s.input.len and c == '\n') {
            s.pos += 1;
            return s.p.newNode(.linebreak);
        }
        return s.text("\\");
    }

    fn entity(s: *Subject) Error!*Node {
        s.pos += 1;
        var room: [8]u8 = undefined;
        if (decodeEntity(s.input[s.pos..], &room)) |found| {
            s.pos += found.length;
            return s.text(try s.p.arena.dupe(u8, found.text));
        }
        return s.text("&");
    }

    fn codeSpan(s: *Subject) Error!*Node {
        const from = s.pos;
        while (s.peek() == '`') s.pos += 1;
        const open = s.pos - from;
        const after = s.pos;
        if (try s.closingBackticks(open)) |end| {
            s.pos = end;
            const node = try s.p.newNode(.code);
            node.literal = try normalizeCode(s.p.arena, s.input[after .. end - open]);
            return node;
        }
        s.pos = after;
        return s.text(s.input[from..after]);
    }

    /// Where the run of exactly `length` backticks after `pos` ends.
    fn closingBackticks(s: *Subject, length: usize) Error!?usize {
        if (length > most_backticks) return null;
        if (s.p.backticks.len == 0) s.p.backticks = try s.p.arena.alloc(usize, most_backticks + 1);
        if (!s.backticks_cleared) {
            @memset(s.p.backticks, 0);
            s.backticks_cleared = true;
        }
        if (s.scanned_for_backticks and s.p.backticks[length] <= s.pos) return null;
        var i = s.pos;
        while (true) {
            while (i < s.input.len and s.input[i] != '`') i += 1;
            if (i >= s.input.len) break;
            const run_from = i;
            while (i < s.input.len and s.input[i] == '`') i += 1;
            const run = i - run_from;
            if (run <= most_backticks) s.p.backticks[run] = run_from;
            if (run == length) return i;
        }
        s.scanned_for_backticks = true;
        return null;
    }

    fn pointyBrace(s: *Subject) Error!*Node {
        s.pos += 1;
        const rest = s.input[s.pos..];
        if (scanAutolinkUri(rest)) |length| {
            s.pos += length;
            return s.autolink(rest[0 .. length - 1], false);
        }
        if (scanAutolinkEmail(rest)) |length| {
            s.pos += length;
            return s.autolink(rest[0 .. length - 1], true);
        }
        if (s.rawHtml(rest)) |length| {
            const node = try s.p.newNode(.html_inline);
            node.literal = s.input[s.pos - 1 .. s.pos + length];
            s.pos += length;
            return node;
        }
        return s.text("<");
    }

    fn autolink(s: *Subject, url: []const u8, email: bool) Error!*Node {
        const p = s.p;
        const link = try p.newNode(.link);
        const clean = try p.unescapeEntities(std.mem.trim(u8, url, whitespace));
        link.literal = if (email) try std.mem.concat(p.arena, u8, &.{ "mailto:", clean }) else clean;
        appendChild(link, try s.text(try p.unescapeEntities(url)));
        return link;
    }

    /// Raw HTML after a `<`: a tag, a comment, a processing instruction, a
    /// declaration or a CDATA section. The bytes after the `<`.
    fn rawHtml(s: *Subject, rest: []const u8) ?usize {
        if (rest.len < 1) return null;
        if (rest[0] == '!') {
            if (std.mem.startsWith(u8, rest, "!--")) {
                if (rest.len > 3 and rest[3] == '>') return 4;
                if (rest.len > 4 and rest[3] == '-' and rest[4] == '>') return 5;
                if (s.no_comment_end) return null;
                if (std.mem.indexOfPos(u8, rest, 3, "-->")) |end| return end + 3;
                s.no_comment_end = true;
                return null;
            }
            if (std.mem.startsWith(u8, rest, "![CDATA[")) {
                if (s.no_cdata_end) return null;
                if (std.mem.indexOfPos(u8, rest, 8, "]]>")) |end| return end + 3;
                s.no_cdata_end = true;
                return null;
            }
            if (rest.len > 1 and isAlpha(rest[1])) {
                if (s.no_declaration_end) return null;
                if (std.mem.indexOfScalarPos(u8, rest, 2, '>')) |end| return end + 1;
                s.no_declaration_end = true;
                return null;
            }
            return null;
        }
        if (rest[0] == '?') {
            if (s.no_pi_end) return null;
            if (std.mem.indexOfPos(u8, rest, 1, "?>")) |end| return end + 2;
            s.no_pi_end = true;
            return null;
        }
        if (rest[0] == '/') return scanClosingTag(rest);
        return scanOpenTag(rest);
    }

    fn scanDelims(s: *Subject, c: u8) Flank {
        const before: u32 = if (s.pos == 0) '\n' else utf8.readLast(s.input[0..s.pos]).char;
        const from = s.pos;
        while (s.peek() == c) s.pos += 1;
        const count = s.pos - from;
        const after: u32 = if (s.pos >= s.input.len) '\n' else utf8.read(s.input[s.pos..]).char;
        const unicode_base = s.p.unicode_base;
        const space_before = isUnicodeSpace(unicode_base, before);
        const space_after = isUnicodeSpace(unicode_base, after);
        const punct_before = isUnicodePunct(unicode_base, before);
        const punct_after = isUnicodePunct(unicode_base, after);
        const left = !space_after and (!punct_after or space_before or punct_before);
        const right = !space_before and (!punct_before or space_after or punct_after);
        if (c == '_') return .{
            .count = count,
            .left = left,
            .right = right,
            .can_open = left and (!right or punct_before),
            .can_close = right and (!left or punct_after),
        };
        return .{ .count = count, .left = left, .right = right, .can_open = left, .can_close = right };
    }

    fn delimiterRun(s: *Subject, c: u8) Error!*Node {
        const flank = s.scanDelims(c);
        const node = try s.text(s.input[s.pos - flank.count .. s.pos]);
        if (c == '~') {
            if ((flank.left or flank.right) and flank.count <= 2) try s.pushDelimiter(c, flank.left, flank.right, node, flank.count);
        } else if (flank.can_open or flank.can_close) try s.pushDelimiter(c, flank.can_open, flank.can_close, node, flank.count);
        return node;
    }

    fn pushDelimiter(s: *Subject, c: u8, can_open: bool, can_close: bool, node: *Node, length: usize) Error!void {
        const d = try s.p.arena.create(Delimiter);
        d.* = .{
            .prev = s.last_delim,
            .node = node,
            .position = s.pos,
            .char = c,
            .length = length,
            .can_open = can_open,
            .can_close = can_close,
        };
        if (s.last_delim) |last| last.next = d;
        s.last_delim = d;
    }

    fn removeDelimiter(s: *Subject, d: *Delimiter) void {
        if (d.next) |next| next.prev = d.prev else s.last_delim = d.prev;
        if (d.prev) |prev| prev.next = d.next;
    }

    fn pushBracket(s: *Subject, image: bool, node: *Node) Error!void {
        if (s.last_bracket) |last| last.bracket_after = true;
        const b = try s.p.arena.create(Bracket);
        b.* = .{ .prev = s.last_bracket, .node = node, .position = s.pos, .image = image };
        s.last_bracket = b;
        if (!image) s.no_link_openers = false;
    }

    fn popBracket(s: *Subject) void {
        if (s.last_bracket) |b| s.last_bracket = b.prev;
    }

    /// `[label]` at `pos`: what is between the brackets, trimmed, with
    /// `pos` past it; null and `pos` where it was for none.
    fn linkLabel(s: *Subject) ?[]const u8 {
        const from = s.pos;
        if (s.peek() != '[') return null;
        s.pos += 1;
        var length: usize = 0;
        while (s.pos < s.input.len) {
            const c = s.input[s.pos];
            if (c == '[' or c == ']') break;
            if (c == '\\') {
                s.pos += 1;
                length += 1;
                if (s.pos < s.input.len and isPunct(s.input[s.pos])) {
                    s.pos += 1;
                    length += 1;
                }
            } else {
                s.pos += 1;
                length += 1;
            }
            if (length > 999) {
                s.pos = from;
                return null;
            }
        }
        if (s.pos < s.input.len and s.input[s.pos] == ']') {
            const raw = std.mem.trim(u8, s.input[from + 1 .. s.pos], whitespace);
            s.pos += 1;
            return raw;
        }
        s.pos = from;
        return null;
    }

    /// A `]`: a link or a picture of what follows the last bracket, where
    /// a destination or a definition follows; else the `]` as text.
    fn closeBracket(s: *Subject) Error!?*Node {
        const p = s.p;
        s.pos += 1;
        const initial = s.pos;
        const opener = s.last_bracket orelse return try s.text("]");
        const image = opener.image;
        if (!image and s.no_link_openers) {
            s.popBracket();
            return try s.text("]");
        }

        var url: []const u8 = "";
        var title: []const u8 = "";
        var matched = false;
        if (s.peek() == '(') {
            const spaces = spaceChars(s.input, s.pos + 1);
            if (scanLinkUrl(s.input, s.pos + 1 + spaces)) |destination| {
                const end_url = s.pos + 1 + spaces + destination.length;
                const start_title = end_url + spaceChars(s.input, end_url);
                const end_title = if (start_title == end_url) start_title else start_title + scanLinkTitle(s.input, start_title);
                const end_all = end_title + spaceChars(s.input, end_title);
                if (end_all < s.input.len and s.input[end_all] == ')') {
                    s.pos = end_all + 1;
                    url = try p.cleanUrl(destination.text);
                    title = try p.cleanTitle(s.input[start_title..end_title]);
                    matched = true;
                }
            }
        }
        if (!matched) {
            var label = s.linkLabel();
            if (label == null) s.pos = initial;
            if ((label == null or label.?.len == 0) and !opener.bracket_after) {
                label = s.input[opener.position .. initial - 1];
            }
            if (label) |name| {
                if (try p.lookup(name)) |ref| {
                    url = ref.url;
                    title = ref.title;
                    matched = true;
                }
            }
        }
        if (!matched) {
            s.popBracket();
            s.pos = initial;
            return try s.text("]");
        }

        const link = try p.newNode(if (image) .image else .link);
        link.literal = url;
        link.title = title;
        insertBefore(opener.node, link);
        var at = opener.node.next;
        while (at) |node| {
            const next = node.next;
            unlink(node);
            appendChild(link, node);
            at = next;
        }
        unlink(opener.node);
        try s.processEmphasis(opener.position);
        s.popBracket();
        // No link in a link.
        if (!image) s.no_link_openers = true;
        return null;
    }

    /// The runs of delimiters after `stack_bottom` matched into emphasis,
    /// strong emphasis and (gfm) struck-out text, as CommonMark's
    /// "process emphasis" matches them.
    fn processEmphasis(s: *Subject, stack_bottom: usize) Error!void {
        var openers_bottom: [20]usize = @splat(stack_bottom);
        var closer: ?*Delimiter = null;
        var candidate = s.last_delim;
        while (candidate) |it| {
            if (it.position < stack_bottom) break;
            closer = it;
            candidate = it.prev;
        }
        while (closer) |cl| {
            if (!cl.can_close) {
                closer = cl.next;
                continue;
            }
            const both: usize = if (cl.can_open) 3 else 0;
            const index: usize = switch (cl.char) {
                '_' => 2 + both + cl.length % 3,
                '*' => 8 + both + cl.length % 3,
                else => 14 + both + cl.length % 3,
            };
            var opener = cl.prev;
            var found = false;
            while (opener) |op| {
                if (op.position < openers_bottom[index]) break;
                if (op.can_open and op.char == cl.char) {
                    if (!(cl.can_open or op.can_close) or cl.length % 3 == 0 or (op.length + cl.length) % 3 != 0) {
                        found = true;
                        break;
                    }
                }
                opener = op.prev;
            }
            if (found) {
                closer = if (cl.char == '~') s.insertStrikethrough(opener.?, cl) else try s.insertEmphasis(opener.?, cl);
            } else {
                closer = cl.next;
                openers_bottom[index] = cl.position;
                if (!cl.can_open) s.removeDelimiter(cl);
            }
        }
        while (s.last_delim) |d| {
            if (d.position < stack_bottom) break;
            s.removeDelimiter(d);
        }
    }

    fn insertEmphasis(s: *Subject, opener: *Delimiter, closer: *Delimiter) Error!?*Delimiter {
        const open_node = opener.node;
        const close_node = closer.node;
        const use: usize = if (open_node.literal.len >= 2 and close_node.literal.len >= 2) 2 else 1;
        open_node.literal = open_node.literal[0 .. open_node.literal.len - use];
        close_node.literal = close_node.literal[0 .. close_node.literal.len - use];
        var between = closer.prev;
        while (between) |d| {
            if (d == opener) break;
            const prev = d.prev;
            s.removeDelimiter(d);
            between = prev;
        }
        const emph = try s.p.newNode(if (use == 1) .emph else .strong);
        var at = open_node.next;
        while (at) |node| {
            if (node == close_node) break;
            const next = node.next;
            unlink(node);
            appendChild(emph, node);
            at = next;
        }
        insertAfter(open_node, emph);
        if (open_node.literal.len == 0) {
            unlink(open_node);
            s.removeDelimiter(opener);
        }
        if (close_node.literal.len == 0) {
            unlink(close_node);
            const next = closer.next;
            s.removeDelimiter(closer);
            return next;
        }
        return closer;
    }

    /// cmark-gfm's struck-out text: runs of the same length, the opener's
    /// text node made the struck-out one.
    fn insertStrikethrough(s: *Subject, opener: *Delimiter, closer: *Delimiter) ?*Delimiter {
        const next_closer = closer.next;
        const strike = opener.node;
        if (opener.node.literal.len == closer.node.literal.len) {
            strike.kind = .strikethrough;
            strike.literal = "";
            var at = strike.next;
            while (at) |node| {
                if (node == closer.node) break;
                const next = node.next;
                unlink(node);
                appendChild(strike, node);
                at = next;
            }
            unlink(closer.node);
        }
        var d: ?*Delimiter = closer;
        while (d) |it| {
            if (it == opener) break;
            const prev = it.prev;
            s.removeDelimiter(it);
            d = prev;
        }
        s.removeDelimiter(opener);
        return next_closer;
    }

    // --- gfm's links found in text ---

    /// `http://`, `https://` or `ftp://` before a `:` found: the address
    /// as a link, the scheme taken back from the text before it.
    fn urlAutolink(s: *Subject, parent: *Node) Error!?*Node {
        const data = s.input[s.pos..];
        if (data.len < 4 or data[1] != '/' or data[2] != '/') return null;
        var rewind: usize = 0;
        while (rewind < s.pos and isAlpha(s.input[s.pos - rewind - 1])) rewind += 1;
        if (!autolinkSafe(s.p.unicode_base, s.input[s.pos - rewind ..])) return null;
        const domain = checkDomain(s.p.unicode_base, data[3..], true);
        if (domain == 0) return null;
        var end = 3 + domain;
        while (end < data.len and !isSpace(data[end]) and data[end] != '<') end += 1;
        end = autolinkDelim(data, end);
        if (end == 0) return null;
        const url = s.input[s.pos - rewind .. s.pos + end];
        s.pos += end;
        unput(parent, rewind);
        const link = try s.p.newNode(.link);
        link.literal = url;
        appendChild(link, try s.text(url));
        return link;
    }

    /// `www.` after white space, the start or `*_~(`: the address as a
    /// link to `http://` it.
    fn wwwAutolink(s: *Subject) Error!?*Node {
        if (s.pos > 0) {
            const before = s.input[s.pos - 1];
            if (std.mem.indexOfScalar(u8, "*_~(", before) == null and !isSpace(before)) return null;
        }
        const data = s.input[s.pos..];
        if (data.len < 4 or !std.mem.startsWith(u8, data, "www.")) return null;
        var end = checkDomain(s.p.unicode_base, data, false);
        if (end == 0) return null;
        while (end < data.len and !isSpace(data[end]) and data[end] != '<') end += 1;
        end = autolinkDelim(data, end);
        if (end == 0) return null;
        s.pos += end;
        const link = try s.p.newNode(.link);
        link.literal = try std.mem.concat(s.p.arena, u8, &.{ "http://", data[0..end] });
        appendChild(link, try s.text(data[0..end]));
        return link;
    }
};

/// The last `count` bytes of the text at the end of `parent` taken back.
fn unput(parent: *Node, count_in: usize) void {
    var count = count_in;
    var at = parent.last;
    while (count > 0) {
        const node = at orelse return;
        if (node.kind != .text) return;
        if (node.literal.len < count) {
            count -= node.literal.len;
            node.literal = node.literal[0..0];
        } else {
            node.literal = node.literal[0 .. node.literal.len - count];
            count = 0;
        }
        at = node.prev;
    }
}

fn validHostChar(unicode_base: *UnicodeBase, text: []const u8) bool {
    const found = utf8.read(text);
    if (found.broken) return false;
    return !isUnicodeSpace(unicode_base, found.char) and !isUnicodePunctOnly(unicode_base, found.char);
}

fn autolinkSafe(unicode_base: *UnicodeBase, link: []const u8) bool {
    for ([_][]const u8{ "http://", "https://", "ftp://" }) |scheme| {
        if (link.len > scheme.len and startsWithIgnoringCase(link, scheme) and validHostChar(unicode_base, link[scheme.len..])) return true;
    }
    return false;
}

/// A domain at the start of `data`: how far it goes, or 0 where it has an
/// `_` in its last two parts or (unless `short`) no `.`.
fn checkDomain(unicode_base: *UnicodeBase, data: []const u8, short: bool) usize {
    if (data.len == 0) return 0;
    var i: usize = 1;
    var dots: usize = 0;
    var underscores_before: usize = 0;
    var underscores: usize = 0;
    while (i + 1 < data.len) : (i += 1) {
        if (data[i] == '\\' and i + 2 < data.len) i += 1;
        if (data[i] == '_') {
            underscores += 1;
        } else if (data[i] == '.') {
            underscores_before = underscores;
            underscores = 0;
            dots += 1;
        } else if (!validHostChar(unicode_base, data[i..]) and data[i] != '-') break;
    }
    if ((underscores_before > 0 or underscores > 0) and dots <= 10) return 0;
    if (short) return i;
    return if (dots > 0) i else 0;
}

/// Where a link found in text ends: before a `<`, and without the
/// punctuation after it - a `)` only where it closes none opened.
fn autolinkDelim(data: []const u8, end_in: usize) usize {
    var end = end_in;
    var opening: usize = 0;
    var closing: usize = 0;
    var i: usize = 0;
    while (i < end) : (i += 1) {
        const c = data[i];
        if (c == '<') {
            end = i;
            break;
        }
        if (c == '(') opening += 1 else if (c == ')') closing += 1;
    }
    while (end > 0) {
        switch (data[end - 1]) {
            ')' => {
                if (closing <= opening) return end;
                closing -= 1;
                end -= 1;
            },
            '?', '!', '.', ',', ':', '*', '_', '~', '\'', '"' => end -= 1,
            ';' => {
                if (end >= 2) {
                    var new_end = end - 2;
                    while (new_end > 0 and isAlpha(data[new_end])) new_end -= 1;
                    if (new_end < end - 2 and data[new_end] == '&') end = new_end else end -= 1;
                } else end -= 1;
            },
            else => return end,
        }
    }
    return end;
}

/// A code span's text: line ends as spaces, one space off each end where
/// both have one and it is not all spaces.
fn normalizeCode(arena: Allocator, raw: []const u8) Error![]const u8 {
    const out = try arena.alloc(u8, raw.len);
    var nonspace = false;
    for (raw, out) |c, *o| {
        o.* = if (c == '\n') ' ' else c;
        if (c != ' ') nonspace = true;
    }
    if (nonspace and out.len >= 2 and out[0] == ' ' and out[out.len - 1] == ' ') return out[1 .. out.len - 1];
    return out;
}

// --- HTML ---------------------------------------------------------------------

/// The characters an address keeps as they are; the rest are written as
/// `%XX`, `&` as `&amp;` and `'` as `&#x27;`.
fn hrefSafe(c: u8) bool {
    if (isAlnum(c)) return true;
    return std.mem.indexOfScalar(u8, "-_.+!*(),%#@?=;:/$~", c) != null;
}

/// The tags GitHub does not let a document bring (gfm).
const filtered_tags = [_][]const u8{ "title", "textarea", "style", "xmp", "iframe", "noembed", "noframes", "script", "plaintext" };

fn isFilteredTag(text: []const u8) bool {
    if (text.len < 3 or text[0] != '<') return false;
    var i: usize = 1;
    if (text[i] == '/') i += 1;
    for (filtered_tags) |name| {
        if (!startsWithIgnoringCase(text[i..], name)) continue;
        const after = i + name.len;
        if (after >= text.len) continue;
        if (isSpace(text[after]) or text[after] == '>') return true;
        if (text[after] == '/' and after + 1 < text.len and text[after + 1] == '>') return true;
    }
    return false;
}

fn firstHeading(root: *Node) ?*Node {
    var found: ?*Node = null;
    var at: ?*Node = root;
    while (at) |node| {
        if (node.kind == .heading) {
            if (node.level == 1) return node;
            if (found == null) found = node;
        }
        at = nextInTree(node, root, holdsBlocks(node.kind));
    }
    return found;
}

/// What a heading says, without its markup.
fn plainText(arena: Allocator, block: *Node) Error![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var at = block.first;
    while (at) |node| {
        switch (node.kind) {
            .text, .code => try out.appendSlice(arena, node.literal),
            .softbreak, .linebreak => try out.append(arena, ' '),
            else => {},
        }
        at = nextInTree(node, block, true);
    }
    return std.mem.trim(u8, out.items, whitespace);
}

const Writer = struct {
    gpa: Allocator,
    out: *std.ArrayList(u8),
    parser: *Parser,
    /// The picture whose text is being written as its `alt`.
    plain: ?*Node = null,
    in_table_head: bool = false,
    table_body_open: bool = false,

    fn put(w: *Writer, text: []const u8) Error!void {
        try w.out.appendSlice(w.gpa, text);
    }

    fn putChar(w: *Writer, c: u8) Error!void {
        try w.out.append(w.gpa, c);
    }

    /// A line's end, unless what is written ends with one.
    fn cr(w: *Writer) Error!void {
        const items = w.out.items;
        if (items.len > 0 and items[items.len - 1] != '\n') try w.putChar('\n');
    }

    fn escape(w: *Writer, text: []const u8) Error!void {
        var from: usize = 0;
        for (text, 0..) |c, i| {
            const entity: []const u8 = switch (c) {
                '&' => "&amp;",
                '<' => "&lt;",
                '>' => "&gt;",
                '"' => "&quot;",
                else => continue,
            };
            try w.put(text[from..i]);
            try w.put(entity);
            from = i + 1;
        }
        try w.put(text[from..]);
    }

    fn escapeHref(w: *Writer, url: []const u8) Error!void {
        const hex = "0123456789ABCDEF";
        for (url) |c| {
            if (hrefSafe(c)) {
                try w.putChar(c);
            } else if (c == '&') {
                try w.put("&amp;");
            } else if (c == '\'') {
                try w.put("&#x27;");
            } else {
                try w.put(&.{ '%', hex[c >> 4], hex[c & 0xF] });
            }
        }
    }

    /// Raw HTML as written; under `gfm` with the `<` of the tags it may
    /// not bring as `&lt;`.
    fn raw(w: *Writer, text: []const u8) Error!void {
        if (!w.parser.options.gfm) return w.put(text);
        var from: usize = 0;
        var at: usize = 0;
        while (std.mem.indexOfScalarPos(u8, text, at, '<')) |found| : (at = found + 1) {
            if (isFilteredTag(text[found..])) {
                try w.put(text[from..found]);
                try w.put("&lt;");
                from = found + 1;
            }
        }
        try w.put(text[from..]);
    }

    fn document(w: *Writer, root: *Node) Error!void {
        var node = root;
        var entering = true;
        while (true) {
            try w.visit(node, entering);
            if (entering and !isLeaf(node.kind)) {
                if (node.first) |first| {
                    node = first;
                    continue;
                }
                entering = false;
                continue;
            }
            if (node == root) break;
            if (node.next) |next| {
                node = next;
                entering = true;
            } else {
                node = node.parent.?;
                entering = false;
            }
        }
    }

    fn isLeaf(kind: Kind) bool {
        return switch (kind) {
            .text, .softbreak, .linebreak, .code, .html_inline, .code_block, .html_block, .thematic_break => true,
            else => false,
        };
    }

    fn visit(w: *Writer, node: *Node, entering: bool) Error!void {
        if (w.plain) |image| {
            if (node == image and !entering) {
                w.plain = null;
            } else {
                switch (node.kind) {
                    .text, .code, .html_inline => try w.escape(node.literal),
                    .linebreak, .softbreak => try w.putChar(' '),
                    else => {},
                }
                return;
            }
        }
        switch (node.kind) {
            .document => {},
            .block_quote => {
                try w.cr();
                try w.put(if (entering) "<blockquote>\n" else "</blockquote>\n");
            },
            .list => if (entering) {
                try w.cr();
                if (!node.list.ordered) {
                    try w.put("<ul>\n");
                } else if (node.list.start == 1) {
                    try w.put("<ol>\n");
                } else {
                    var room: [32]u8 = undefined;
                    try w.put(std.fmt.bufPrint(&room, "<ol start=\"{d}\">\n", .{node.list.start}) catch unreachable);
                }
            } else try w.put(if (node.list.ordered) "</ol>\n" else "</ul>\n"),
            .item => if (entering) {
                try w.cr();
                try w.put("<li>");
                switch (node.list.task) {
                    .none => {},
                    .open => try w.put("<input type=\"checkbox\" disabled=\"\" /> "),
                    .done => try w.put("<input type=\"checkbox\" checked=\"\" disabled=\"\" /> "),
                }
            } else try w.put("</li>\n"),
            .heading => if (entering) {
                try w.cr();
                try w.put(&.{ '<', 'h', '0' + node.level });
                if (w.parser.options.heading_ids) {
                    const id = try w.slug(node);
                    if (id.len > 0) {
                        try w.put(" id=\"");
                        try w.escape(id);
                        try w.putChar('"');
                    }
                }
                try w.putChar('>');
            } else {
                try w.put(&.{ '<', '/', 'h', '0' + node.level, '>', '\n' });
            },
            .code_block => {
                try w.cr();
                if (node.title.len == 0) {
                    try w.put("<pre><code>");
                } else {
                    var word: usize = 0;
                    while (word < node.title.len and !isSpace(node.title[word])) word += 1;
                    try w.put("<pre><code class=\"");
                    if (!std.mem.startsWith(u8, node.title, "language-")) try w.put("language-");
                    try w.escape(node.title[0..word]);
                    try w.put("\">");
                }
                try w.escape(node.literal);
                try w.put("</code></pre>\n");
            },
            .html_block => {
                try w.cr();
                try w.raw(node.literal);
                try w.cr();
            },
            .thematic_break => {
                try w.cr();
                try w.put("<hr />\n");
            },
            .paragraph => {
                const tight = if (node.parent) |parent| (if (parent.parent) |grand| grand.kind == .list and grand.list.tight else false) else false;
                if (!tight) {
                    if (entering) {
                        try w.cr();
                        try w.put("<p>");
                    } else try w.put("</p>\n");
                }
            },
            .table => if (entering) {
                try w.cr();
                try w.put("<table>");
                w.table_body_open = false;
            } else {
                if (w.table_body_open) {
                    try w.cr();
                    try w.put("</tbody>");
                    try w.cr();
                }
                w.table_body_open = false;
                try w.cr();
                try w.put("</table>");
                try w.cr();
            },
            .table_row => if (entering) {
                try w.cr();
                if (node.header) {
                    w.in_table_head = true;
                    try w.put("<thead>");
                    try w.cr();
                } else if (!w.table_body_open) {
                    try w.put("<tbody>");
                    try w.cr();
                    w.table_body_open = true;
                }
                try w.put("<tr>");
            } else {
                try w.cr();
                try w.put("</tr>");
                if (node.header) {
                    try w.cr();
                    try w.put("</thead>");
                    w.in_table_head = false;
                }
            },
            .table_cell => if (entering) {
                try w.cr();
                try w.put(if (w.in_table_head) "<th" else "<td");
                const table = node.parent.?.parent.?;
                if (node.column < table.aligns.len) switch (table.aligns[node.column]) {
                    .none => {},
                    .left => try w.put(" align=\"left\""),
                    .center => try w.put(" align=\"center\""),
                    .right => try w.put(" align=\"right\""),
                };
                try w.putChar('>');
            } else try w.put(if (w.in_table_head) "</th>" else "</td>"),
            .text => try w.escape(node.literal),
            .linebreak => try w.put("<br />\n"),
            .softbreak => try w.putChar('\n'),
            .code => {
                try w.put("<code>");
                try w.escape(node.literal);
                try w.put("</code>");
            },
            .html_inline => try w.raw(node.literal),
            .strong => try w.put(if (entering) "<strong>" else "</strong>"),
            .emph => try w.put(if (entering) "<em>" else "</em>"),
            .strikethrough => try w.put(if (entering) "<del>" else "</del>"),
            .link => if (entering) {
                try w.put("<a href=\"");
                try w.escapeHref(node.literal);
                if (node.title.len > 0) {
                    try w.put("\" title=\"");
                    try w.escape(node.title);
                }
                try w.put("\">");
            } else try w.put("</a>"),
            .image => if (entering) {
                try w.put("<img src=\"");
                try w.escapeHref(node.literal);
                try w.put("\" alt=\"");
                w.plain = node;
            } else {
                if (node.title.len > 0) {
                    try w.put("\" title=\"");
                    try w.escape(node.title);
                }
                try w.put("\" />");
            },
        }
    }

    /// A heading's name as GitHub makes it: its text in small letters,
    /// without what is no letter, digit, mark, `_`, `-` or space, its
    /// spaces as `-`; `-1`, `-2` after one already given.
    fn slug(w: *Writer, heading: *Node) Error![]const u8 {
        const arena = w.parser.arena;
        const name = try plainText(arena, heading);
        var out: std.ArrayList(u8) = .empty;
        var at: usize = 0;
        while (at < name.len) {
            const char = utf8.next(name, &at);
            if (char == ' ') {
                try out.append(arena, '-');
                continue;
            }
            if (char == '-' or char == '_') {
                try out.append(arena, @intCast(char));
                continue;
            }
            const keep = switch (w.parser.unicode_base.CharClass(char)) {
                .upper, .lower, .title, .letter, .mark, .digit, .number => true,
                else => false,
            };
            if (!keep) continue;
            var room: [4]u8 = undefined;
            const length = utf8.encode(w.parser.unicode_base.LowerChar(char), &room);
            try out.appendSlice(arena, room[0..length]);
        }
        const original = out.items;
        var result = original;
        const slugs = &w.parser.slugs;
        while (slugs.contains(result)) {
            const count = slugs.getPtr(original).?;
            count.* += 1;
            result = try std.fmt.allocPrint(arena, "{s}-{d}", .{ original, count.* });
        }
        try slugs.put(arena, result, 0);
        return result;
    }
};

// --- tests --------------------------------------------------------------------

const testing = std.testing;
const host_rom = @import("host_rom");
const kexec = host_rom.exec;

fn expectHtml(unicode_base: *UnicodeBase, markdown: []const u8, options: Options, expected: []const u8) !void {
    const got = try toHtml(testing.allocator, unicode_base, markdown, options);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

test "blocks: headings, paragraphs, a quote, lists, a listing" {
    const unicode_base = try host_rom.unicode.setUpForTests();
    defer kexec.deinit();
    try expectHtml(unicode_base, "# One\n\nSome *text* and **more**.\n", .{}, "<h1>One</h1>\n<p>Some <em>text</em> and <strong>more</strong>.</p>\n");
    try expectHtml(unicode_base, "> quoted\nlazily\n", .{}, "<blockquote>\n<p>quoted\nlazily</p>\n</blockquote>\n");
    try expectHtml(unicode_base, "- a\n- b\n\n1. c\n", .{}, "<ul>\n<li>a</li>\n<li>b</li>\n</ul>\n<ol>\n<li>c</li>\n</ol>\n");
    try expectHtml(unicode_base, "```zig\nconst a = 1;\n```\n", .{}, "<pre><code class=\"language-zig\">const a = 1;\n</code></pre>\n");
    try expectHtml(unicode_base, "Title\n=====\n", .{}, "<h1>Title</h1>\n");
}

test "links, definitions and pictures" {
    const unicode_base = try host_rom.unicode.setUpForTests();
    defer kexec.deinit();
    try expectHtml(unicode_base, "[a](/u \"t\") ![p](i.png)\n", .{}, "<p><a href=\"/u\" title=\"t\">a</a> <img src=\"i.png\" alt=\"p\" /></p>\n");
    try expectHtml(unicode_base, "[Foo][]\n\n[foo]: /url\n", .{}, "<p><a href=\"/url\">Foo</a></p>\n");
    try expectHtml(unicode_base, "[ẞ]\n\n[SS]: /url\n", .{}, "<p><a href=\"/url\">ẞ</a></p>\n");
    try expectHtml(unicode_base, "<https://example.com/a b>\n", .{}, "<p>&lt;https://example.com/a b&gt;</p>\n");
    try expectHtml(unicode_base, "&auml; &#35; &#x1F600; &nosuch;\n", .{}, "<p>ä # 😀 &amp;nosuch;</p>\n");
}

test "GitHub's extensions" {
    const unicode_base = try host_rom.unicode.setUpForTests();
    defer kexec.deinit();
    try expectHtml(unicode_base, "| a | b |\n|:-|-:|\n| 1 | 2 |\n", .{ .gfm = true },
        \\<table>
        \\<thead>
        \\<tr>
        \\<th align="left">a</th>
        \\<th align="right">b</th>
        \\</tr>
        \\</thead>
        \\<tbody>
        \\<tr>
        \\<td align="left">1</td>
        \\<td align="right">2</td>
        \\</tr>
        \\</tbody>
        \\</table>
        \\
    );
    try expectHtml(unicode_base, "~~gone~~ www.example.com\n", .{ .gfm = true }, "<p><del>gone</del> <a href=\"http://www.example.com\">www.example.com</a></p>\n");
    try expectHtml(unicode_base, "- [ ] to do\n- [x] done\n", .{ .gfm = true }, "<ul>\n<li><input type=\"checkbox\" disabled=\"\" /> to do</li>\n<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /> done</li>\n</ul>\n");
    try expectHtml(unicode_base, "mail me@example.com.\n", .{ .gfm = true }, "<p>mail <a href=\"mailto:me@example.com\">me@example.com</a>.</p>\n");
    try expectHtml(unicode_base, "<script>x</script>\n", .{ .gfm = true }, "&lt;script>x&lt;/script>\n");
}

test "headings named as GitHub names them" {
    const unicode_base = try host_rom.unicode.setUpForTests();
    defer kexec.deinit();
    try expectHtml(unicode_base, "# Hello, World!\n## Hello, World!\n### Ärger `im` Büro\n", .{ .heading_ids = true },
        \\<h1 id="hello-world">Hello, World!</h1>
        \\<h2 id="hello-world-1">Hello, World!</h2>
        \\<h3 id="ärger-im-büro">Ärger <code>im</code> Büro</h3>
        \\
    );
}

test "a page: its head titled by its first heading" {
    const unicode_base = try host_rom.unicode.setUpForTests();
    defer kexec.deinit();
    const got = try toPage(testing.allocator, unicode_base, "Intro\n\n# The *Name*\n", .{});
    defer testing.allocator.free(got);
    try testing.expect(std.mem.indexOf(u8, got, "<title>The Name</title>") != null);
    try testing.expect(std.mem.endsWith(u8, got, "<h1>The <em>Name</em></h1>\n</body>\n</html>\n"));
}

test "deep nesting needs no stack" {
    const unicode_base = try host_rom.unicode.setUpForTests();
    defer kexec.deinit();
    const depth = 5000;
    const source = try testing.allocator.alloc(u8, depth + 2);
    defer testing.allocator.free(source);
    @memset(source[0..depth], '>');
    source[depth] = 'x';
    source[depth + 1] = '\n';
    const got = try toHtml(testing.allocator, unicode_base, source, .{});
    defer testing.allocator.free(got);
    try testing.expect(std.mem.indexOf(u8, got, "<p>x</p>") != null);
}
