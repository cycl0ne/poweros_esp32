// SPDX-License-Identifier: MIT
//! The Inspector's highlighting: the kind of each byte of a line of a
//! style sheet or of an outline, as textedit.gadget's highlight hook
//! gives it (`TEHL_*`). A line is labelled from its own bytes alone, so a
//! comment over several lines shows only on the line it starts.

const std = @import("std");
const te = @import("sdk").gadgets.textedit;

fn isName(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '-' or c == '_' or c >= 0x80;
}

fn fill(kinds: []u8, from: usize, to: usize, kind: u8) void {
    @memset(kinds[from..@min(to, kinds.len)], kind);
}

/// Where the quoted string starting at `at` ends, past its quote.
fn stringEnd(text: []const u8, at: usize) usize {
    const quote = text[at];
    var i = at + 1;
    while (i < text.len and text[i] != quote) : (i += 1) {
        if (text[i] == '\\') i += 1;
    }
    return @min(i + 1, text.len);
}

/// A line of CSS: comments, strings, at-rules and `!important`, the
/// property names, functions and custom properties, numbers and hex
/// colours.
pub fn css(text: []const u8, kinds: []u8) void {
    // A declaration's name: the line's first name, followed by a colon
    // and no brace (`a:hover {` is a selector).
    const declaration = std.mem.indexOfScalar(u8, text, '{') == null;
    var i: usize = 0;
    var first_name = true;
    while (i < text.len) {
        const c = text[i];
        if (c == '/' and i + 1 < text.len and text[i + 1] == '*') {
            const end = if (std.mem.indexOfPos(u8, text, i + 2, "*/")) |e| e + 2 else text.len;
            fill(kinds, i, end, te.TEHL_COMMENT);
            i = end;
        } else if (c == '"' or c == '\'') {
            const end = stringEnd(text, i);
            fill(kinds, i, end, te.TEHL_STRING);
            i = end;
        } else if (c == '@' or c == '!') {
            var end = i + 1;
            while (end < text.len and isName(text[end])) end += 1;
            fill(kinds, i, end, te.TEHL_KEYWORD);
            i = end;
        } else if (std.ascii.isDigit(c) or (c == '.' and i + 1 < text.len and std.ascii.isDigit(text[i + 1]) and (i == 0 or !isName(text[i - 1])))) {
            var end = i;
            while (end < text.len and (std.ascii.isDigit(text[end]) or text[end] == '.')) end += 1;
            while (end < text.len and (std.ascii.isAlphabetic(text[end]) or text[end] == '%')) end += 1;
            fill(kinds, i, end, te.TEHL_NUMBER);
            i = end;
            first_name = false;
        } else if (c == '#' and declaration) {
            var end = i + 1;
            while (end < text.len and isName(text[end])) end += 1;
            fill(kinds, i, end, te.TEHL_NUMBER);
            i = end;
        } else if (isName(c)) {
            var end = i;
            while (end < text.len and isName(text[end])) end += 1;
            var after = end;
            while (after < text.len and text[after] == ' ') after += 1;
            const kind = if (std.mem.startsWith(u8, text[i..end], "--"))
                te.TEHL_BUILTIN
            else if (end < text.len and text[end] == '(')
                te.TEHL_BUILTIN
            else if (first_name and declaration and after < text.len and text[after] == ':')
                te.TEHL_TYPE
            else
                te.TEHL_TEXT;
            fill(kinds, i, end, kind);
            first_name = false;
            i = end;
        } else {
            if (c != ' ' and c != '\t') first_name = false;
            i += 1;
        }
    }
}

/// A line of an outline: its comment, the namespace, `#id`, `.class`,
/// `[attribute]`, `:state` and the text.
pub fn outline(text: []const u8, kinds: []u8) void {
    var i: usize = 0;
    while (i < text.len and (text[i] == ' ' or text[i] == '\t')) i += 1;
    if (std.mem.startsWith(u8, text[i..], "//")) return fill(kinds, i, text.len, te.TEHL_COMMENT);
    while (i < text.len) {
        const c = text[i];
        switch (c) {
            '"' => {
                const end = stringEnd(text, i);
                fill(kinds, i, end, te.TEHL_STRING);
                i = end;
            },
            '#', '.', ':' => {
                var end = i + 1;
                while (end < text.len and isName(text[end])) end += 1;
                if (c == ':' and end < text.len and text[end] == '(') {
                    end = if (std.mem.indexOfScalarPos(u8, text, end, ')')) |e| e + 1 else text.len;
                }
                fill(kinds, i, end, switch (c) {
                    '#' => te.TEHL_NUMBER,
                    '.' => te.TEHL_TYPE,
                    else => te.TEHL_KEYWORD,
                });
                i = end;
            },
            '[' => {
                var end = i + 1;
                while (end < text.len and text[end] != ']') : (end += 1) {
                    if (text[end] == '"' or text[end] == '\'') end = stringEnd(text, end) - 1;
                }
                fill(kinds, i, end + 1, te.TEHL_BUILTIN);
                i = end + 1;
            },
            '|' => {
                fill(kinds, 0, i + 1, te.TEHL_KEYWORD);
                // The name before it was the namespace; the indent stays.
                var start: usize = 0;
                while (start < text.len and (text[start] == ' ' or text[start] == '\t')) start += 1;
                fill(kinds, 0, start, te.TEHL_TEXT);
                i += 1;
            },
            else => i += 1,
        }
    }
}

fn expectKinds(comptime label: fn ([]const u8, []u8) void, text: []const u8, want: []const u8) !void {
    var kinds: [128]u8 = @splat(te.TEHL_TEXT);
    label(text, kinds[0..text.len]);
    var got: [128]u8 = undefined;
    for (kinds[0..text.len], 0..) |k, i| got[i] = ".ktbsnc"[k];
    try std.testing.expectEqualStrings(want, got[0..text.len]);
}

test "a sheet's lines highlighted" {
    try expectKinds(css, "  color: var(--accent); /* x */", "..ttttt..bbb.bbbbbbbb...ccccccc");
    try expectKinds(css, "a:hover { margin: 1.5em 50% }", "..................nnnnn.nnn..");
    try expectKinds(css, "@media (max-width: 600px) {", "kkkkkk.............nnnnn...");
    try expectKinds(css, "  border: 1px solid #FF0 !important;", "..tttttt..nnn.......nnnn.kkkkkkkkkk.");
    try expectKinds(css, "p::before { content: \"\\BB \"; }", ".....................ssssss...");
}

test "an outline's lines highlighted" {
    try expectKinds(outline, "  li#a.b[x=\"]\"]:hover \"t\"", "....nnttbbbbbbbkkkkkk.sss");
    try expectKinds(outline, "svg|circle:state(x)", "kkkk......kkkkkkkkk");
    try expectKinds(outline, "  // a comment", "..cccccccccccc");
}
