// SPDX-License-Identifier: MIT
//! A URL's text directives (URL Fragment Text Directives, `#:~:text=`):
//! each read - `text=[prefix-,]start[,end][,-suffix]`, its parts
//! percent-encoded - and the text it names found on the page as it is
//! laid out, the first that fits (html.library 1.6, E46). The page's
//! text is read as it is shown: its white space collapsed, generated
//! content and what is not drawn left out; a block, an inline block, a
//! float or a box positioned out of the flow a text of its own, which a
//! start or an end found does not run across - a range from a start to
//! an end may. A part found begins and ends where a word does; case is
//! not told apart in ASCII. A prefix found is followed by the start, a
//! suffix follows the range, with nothing but white space between,
//! across blocks as well.

const std = @import("std");
const sdk_html = @import("sdk").html;
const tree = @import("../tree.zig");
const memory_mod = @import("../memory.zig");
const box_mod = @import("box.zig");
const line = @import("line.zig");

const Node = tree.Node;
const Box = box_mod.Box;
const List = memory_mod.List;
const Memory = memory_mod.Memory;

pub const Error = memory_mod.Error;

/// A text found: from its first place to its last.
pub const Range = [2]sdk_html.Place;

/// The ranges the text directives in `directives` name, found on the
/// page laid out under `root`, appended to `out` in the order they are
/// given: one for each directive whose text is there. `directives` is a
/// URL's fragment directive - what follows `:~:`, the `:~:` and what is
/// before it taken off where they are given -, directives other than
/// `text=` passed by.
pub fn find(memory: Memory, root: *const Box, directives: []const u8, out: *List(Range)) Error!void {
    var rest = directives;
    if (std.mem.indexOf(u8, rest, ":~:")) |at| rest = rest[at + 3 ..];
    if (rest.len == 0) return;
    var s = Stream{ .memory = memory };
    defer s.deinit();
    try s.collect(root);
    try s.boundary();
    var parts = std.mem.splitScalar(u8, rest, '&');
    while (parts.next()) |one| {
        if (!std.mem.startsWith(u8, one, "text=")) continue;
        var d = Directive{};
        defer d.deinit(memory);
        if (!try d.read(memory, one["text=".len..])) continue;
        const found = s.search(&d) orelse continue;
        const first = s.map.items()[found[0]];
        const last = s.map.items()[found[1] - 1];
        try out.append(memory, .{
            .{ .node = first.node, .offset = first.from },
            .{ .node = last.node, .offset = last.to },
        });
    }
}

/// A text directive read: its parts percent-decoded, their white space
/// collapsed and their ASCII letters made small.
const Directive = struct {
    prefix: List(u8) = .{},
    start: List(u8) = .{},
    end: List(u8) = .{},
    suffix: List(u8) = .{},
    has_prefix: bool = false,
    has_end: bool = false,
    has_suffix: bool = false,

    fn deinit(d: *Directive, memory: Memory) void {
        d.prefix.deinit(memory);
        d.start.deinit(memory);
        d.end.deinit(memory);
        d.suffix.deinit(memory);
    }

    /// Whether `value` is a text directive's: one to four parts split at
    /// commas, a first that ends with `-` the prefix, a last that begins
    /// with one the suffix, and a start - none of them empty.
    fn read(d: *Directive, memory: Memory, value: []const u8) Error!bool {
        var raw: [4][]const u8 = undefined;
        var n: usize = 0;
        var it = std.mem.splitScalar(u8, value, ',');
        while (it.next()) |p| {
            if (n == raw.len) return false;
            raw[n] = p;
            n += 1;
        }
        var first: usize = 0;
        var last: usize = n;
        if (n > 1 and std.mem.endsWith(u8, raw[0], "-")) {
            d.has_prefix = true;
            try decode(memory, raw[0][0 .. raw[0].len - 1], &d.prefix);
            if (d.prefix.len == 0) return false;
            first = 1;
        }
        if (last - first > 1 and std.mem.startsWith(u8, raw[n - 1], "-")) {
            d.has_suffix = true;
            try decode(memory, raw[n - 1][1..], &d.suffix);
            if (d.suffix.len == 0) return false;
            last = n - 1;
        }
        switch (last - first) {
            1 => {},
            2 => {
                d.has_end = true;
                try decode(memory, raw[first + 1], &d.end);
                if (d.end.len == 0) return false;
            },
            else => return false,
        }
        // A part that is a prefix or a suffix where it should not be.
        if (std.mem.endsWith(u8, raw[first], "-") or std.mem.startsWith(u8, raw[first], "-")) return false;
        try decode(memory, raw[first], &d.start);
        return d.start.len > 0;
    }
};

/// `raw` percent-decoded into `out`, its white space collapsed to one
/// space - kept at its ends, as a browser keeps it -, its ASCII letters
/// made small.
fn decode(memory: Memory, raw: []const u8, out: *List(u8)) Error!void {
    var i: usize = 0;
    while (i < raw.len) : (i += 1) {
        var c = raw[i];
        if (c == '%' and i + 2 < raw.len) {
            const v = std.fmt.parseInt(u8, raw[i + 1 .. i + 3], 16) catch null;
            if (v) |byte| {
                c = byte;
                i += 2;
            }
        }
        if (isSpace(c)) {
            const t = out.items();
            if (t.len == 0 or t[t.len - 1] != ' ') try out.append(memory, ' ');
            continue;
        }
        try out.append(memory, std.ascii.toLower(c));
    }
}

fn isSpace(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0C;
}

/// A letter or a digit of a word: ASCII's, and any byte of a character
/// past it.
fn isWord(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c >= 0x80;
}

/// A byte of the page's text read, and where it came from: the text
/// node and the bytes of it; none for a block's boundary.
const Char = struct { node: ?*const Node, from: u32, to: u32 };

/// The page's text as it is read, a 0 between blocks.
const Stream = struct {
    memory: Memory,
    text: List(u8) = .{},
    map: List(Char) = .{},

    fn deinit(s: *Stream) void {
        s.text.deinit(s.memory);
        s.map.deinit(s.memory);
    }

    fn add(s: *Stream, c: u8, ch: Char) Error!void {
        const t = s.text.items();
        // A no-break space (U+00A0) is white space too: its two bytes
        // one space.
        if (c == 0xA0 and t.len > 0 and t[t.len - 1] == 0xC2) {
            if (t.len > 1 and (t[t.len - 2] == ' ' or t[t.len - 2] == 0)) {
                s.text.len -= 1;
                s.map.len -= 1;
                return;
            }
            t[t.len - 1] = ' ';
            s.map.items()[t.len - 1].to = ch.to;
            return;
        }
        // White space collapsed, none after a boundary.
        if (c == ' ' and (t.len == 0 or t[t.len - 1] == ' ' or t[t.len - 1] == 0)) return;
        try s.text.append(s.memory, c);
        try s.map.append(s.memory, ch);
    }

    fn boundary(s: *Stream) Error!void {
        const t = s.text.items();
        if (t.len > 0 and t[t.len - 1] == 0) return;
        try s.text.append(s.memory, 0);
        try s.map.append(s.memory, .{ .node = null, .from = 0, .to = 0 });
    }

    /// The text of `box` and of what it holds, in the order of the tree.
    fn collect(s: *Stream, box: *const Box) Error!void {
        if (box.flags.clamped or box.flags.skipped) return;
        if (box.lines) |ls| {
            try s.boundary();
            for (ls.items) |*it| switch (it.kind) {
                .text => try s.item(ls, it),
                .atomic, .out => {
                    try s.boundary();
                    try s.collect(it.box);
                    try s.boundary();
                },
                .line_break => try s.add(' ', .{ .node = it.box.node, .from = 0, .to = 0 }),
                else => {},
            };
            try s.boundary();
            return;
        }
        var child = box.first;
        while (child) |c| : (child = c.next) try s.collect(c);
    }

    /// A run of text: its bytes in the block's text, each with the bytes
    /// of its node they came from.
    fn item(s: *Stream, ls: *const box_mod.Lines, it: *const box_mod.Item) Error!void {
        // Generated content, and text not shown, are not searched.
        if (it.box.pseudo != .none or it.box.flags.hidden) return;
        const node = it.box.node orelse return;
        var w = line.Walk.of(ls.anchors, it);
        while (w.next()) |step| {
            if (step.end <= step.start or step.end > ls.text.len) continue;
            const ch = Char{ .node = node, .from = @intCast(step.from), .to = @intCast(step.to) };
            for (ls.text[step.start..step.end]) |c| {
                try s.add(if (step.space or isSpace(c)) ' ' else std.ascii.toLower(c), ch);
            }
        }
    }

    /// A word's boundary at `p`: the text's start or end, or not a
    /// word's character on both sides.
    fn atBoundary(s: *const Stream, p: usize) bool {
        const t = s.text.items();
        if (p == 0 or p >= t.len) return true;
        return !(isWord(t[p - 1]) and isWord(t[p]));
    }

    /// Whether `term` is at `p`, a word's boundary at each end.
    fn matchesAt(s: *const Stream, term: []const u8, p: usize) bool {
        const t = s.text.items();
        if (p + term.len > t.len) return false;
        if (!std.mem.eql(u8, t[p .. p + term.len], term)) return false;
        return s.atBoundary(p) and s.atBoundary(p + term.len);
    }

    /// The first place from `from` on that `term` is at.
    fn findFrom(s: *const Stream, term: []const u8, from: usize) ?usize {
        const t = s.text.items();
        var at = from;
        while (std.mem.indexOfPos(u8, t, at, term)) |p| {
            if (s.atBoundary(p) and s.atBoundary(p + term.len)) return p;
            at = p + 1;
        }
        return null;
    }

    /// `p` past white space and blocks' boundaries.
    fn skipSpace(s: *const Stream, p: usize) usize {
        const t = s.text.items();
        var at = p;
        while (at < t.len and (t[at] == ' ' or t[at] == 0)) at += 1;
        return at;
    }

    /// Where the directive's text is: from its start's first byte to
    /// past its end's - its start's - last; none where it is not.
    fn search(s: *const Stream, d: *const Directive) ?[2]usize {
        const start = d.start.items();
        var from: usize = 0;
        while (true) {
            var at: usize = undefined;
            if (d.has_prefix) {
                const prefix = d.prefix.items();
                const p = s.findFrom(prefix, from) orelse return null;
                from = p + 1;
                at = s.skipSpace(p + prefix.len);
                if (!s.matchesAt(start, at)) continue;
            } else {
                at = s.findFrom(start, from) orelse return null;
                from = at + 1;
            }
            var past = at + start.len;
            if (d.has_end) {
                const end = d.end.items();
                const e = s.findFrom(end, past) orelse return null;
                past = e + end.len;
            }
            if (d.has_suffix) {
                if (!s.matchesAt(d.suffix.items(), s.skipSpace(past))) continue;
            }
            return .{ at, past };
        }
    }
};
