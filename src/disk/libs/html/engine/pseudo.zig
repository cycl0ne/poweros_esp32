// SPDX-License-Identifier: MIT
//! A processing instruction's pseudo-attributes - `<?start name="x">` -
//! read as the DOM reads a ProcessingInstruction's attribute map: its
//! data by xml-stylesheet's rules for parsing pseudo-attributes from a
//! string (`PseudoAtt? (S PseudoAtt)* S?`, each `Name S? = S? value`,
//! the value quoted, with character references and the five predefined
//! entities). Data that is anything else, or that names one twice, has
//! none.

const std = @import("std");
const mem = std.mem;
const xmlchar = @import("xmlchar.zig");

pub const Attribute = struct {
    name: []const u8,
    /// The value as written between its quotes; `eql` and `decode` read
    /// its references.
    raw: []const u8,

    /// Whether the value, its references read, is `text`.
    pub fn eql(a: Attribute, text: []const u8) bool {
        var at: usize = 0;
        var i: usize = 0;
        var room: [4]u8 = undefined;
        while (i < a.raw.len) {
            const piece: []const u8 = if (a.raw[i] == '&') blk: {
                const ref = reference(a.raw, i).?;
                i += ref.len;
                const n = std.unicode.utf8Encode(ref.cp, &room) catch unreachable;
                break :blk room[0..n];
            } else blk: {
                i += 1;
                break :blk a.raw[i - 1 .. i];
            };
            if (at + piece.len > text.len or !mem.eql(u8, text[at..][0..piece.len], piece)) return false;
            at += piece.len;
        }
        return at == text.len;
    }

    /// The value with its references read, into `room`, which holds at
    /// least `raw.len` bytes: a reference is never shorter than what it
    /// stands for.
    pub fn decode(a: Attribute, room: []u8) []const u8 {
        var out: usize = 0;
        var i: usize = 0;
        while (i < a.raw.len) {
            if (a.raw[i] == '&') {
                const ref = reference(a.raw, i).?;
                i += ref.len;
                out += std.unicode.utf8Encode(ref.cp, room[out..]) catch unreachable;
            } else {
                room[out] = a.raw[i];
                out += 1;
                i += 1;
            }
        }
        return room[0..out];
    }
};

/// A reference at `s[i]` (`&`): `&#…;`, `&#x…;` naming an XML character,
/// or one of the five predefined entities.
fn reference(s: []const u8, i: usize) ?struct { cp: u21, len: usize } {
    const rest = s[i..];
    const predefined = [_]struct { []const u8, u21 }{
        .{ "&amp;", '&' }, .{ "&lt;", '<' }, .{ "&gt;", '>' }, .{ "&quot;", '"' }, .{ "&apos;", '\'' },
    };
    for (predefined) |p| if (mem.startsWith(u8, rest, p[0])) return .{ .cp = p[1], .len = p[0].len };
    if (!mem.startsWith(u8, rest, "&#")) return null;
    const hex = rest.len > 2 and rest[2] == 'x';
    var j: usize = if (hex) 3 else 2;
    const digits = j;
    var value: u32 = 0;
    while (j < rest.len) : (j += 1) {
        const d: u32 = switch (rest[j]) {
            '0'...'9' => rest[j] - '0',
            'a'...'f' => if (hex) rest[j] - 'a' + 10 else break,
            'A'...'F' => if (hex) rest[j] - 'A' + 10 else break,
            else => break,
        };
        value = value * (if (hex) @as(u32, 16) else 10) + d;
        if (value > 0x10FFFF) return null;
    }
    if (j == digits or j >= rest.len or rest[j] != ';') return null;
    const cp: u21 = @intCast(value);
    if (!xmlchar.isChar(cp)) return null;
    return .{ .cp = cp, .len = j + 1 };
}

/// The pseudo-attributes of a processing instruction's data, one after
/// another.
const Reader = struct {
    data: []const u8,
    i: usize = 0,
    count: usize = 0,

    fn skipSpace(r: *Reader) void {
        while (r.i < r.data.len and xmlchar.isSpace(r.data[r.i])) r.i += 1;
    }

    /// The next pseudo-attribute; null after the last; an error where
    /// the data does not go on as pseudo-attributes do.
    fn next(r: *Reader) error{Invalid}!?Attribute {
        const before = r.i;
        r.skipSpace();
        if (r.i >= r.data.len) return null;
        if (r.count > 0 and r.i == before) return error.Invalid;
        const name_start = r.i;
        while (r.i < r.data.len) {
            const c = xmlchar.decodeAt(r.data, r.i);
            const ok = if (r.i == name_start) xmlchar.isNameStart(c.cp) else xmlchar.isNameChar(c.cp);
            if (!ok) break;
            r.i += c.len;
        }
        if (r.i == name_start) return error.Invalid;
        const name = r.data[name_start..r.i];
        r.skipSpace();
        if (r.i >= r.data.len or r.data[r.i] != '=') return error.Invalid;
        r.i += 1;
        r.skipSpace();
        if (r.i >= r.data.len or (r.data[r.i] != '"' and r.data[r.i] != '\'')) return error.Invalid;
        const quote = r.data[r.i];
        r.i += 1;
        const value_start = r.i;
        while (true) {
            if (r.i >= r.data.len) return error.Invalid;
            const c = r.data[r.i];
            if (c == quote) break;
            if (c == '<') return error.Invalid;
            if (c == '&') {
                const ref = reference(r.data, r.i) orelse return error.Invalid;
                r.i += ref.len;
                continue;
            }
            const d = xmlchar.decodeAt(r.data, r.i);
            if (!xmlchar.isChar(d.cp)) return error.Invalid;
            r.i += d.len;
        }
        const raw = r.data[value_start..r.i];
        r.i += 1;
        r.count += 1;
        return .{ .name = name, .raw = raw };
    }
};

/// The pseudo-attribute named `name`; null where the data has none of
/// that name, or none at all.
pub fn get(data: []const u8, name: []const u8) ?Attribute {
    var r: Reader = .{ .data = data };
    var found: ?Attribute = null;
    while (r.next() catch return null) |a| {
        // A name given twice leaves the data without any.
        var again: Reader = .{ .data = data };
        while (again.next() catch unreachable) |b| {
            if (b.name.ptr == a.name.ptr) break;
            if (mem.eql(u8, b.name, a.name)) return null;
        }
        if (mem.eql(u8, a.name, name)) found = a;
    }
    return found;
}

test "pseudo-attributes" {
    const testing = std.testing;
    try testing.expect(get("name=\"x\"", "name").?.eql("x"));
    try testing.expect(get("  name = 'x'  ", "name").?.eql("x"));
    try testing.expect(get("a='1' name=\"&#x41;&amp;&#66;\"", "name").?.eql("A&B"));
    var room: [32]u8 = undefined;
    try testing.expectEqualStrings("A&B", get("name=\"&#x41;&amp;&#66;\"", "name").?.decode(&room));
    // Not all pseudo-attributes, one named twice, a bad reference.
    try testing.expect(get("name=\"x\" stray", "name") == null);
    try testing.expect(get("name=\"x\"other='y'", "name") == null);
    try testing.expect(get("name=\"x\" name='y'", "name") == null);
    try testing.expect(get("name=x", "name") == null);
    try testing.expect(get("name=\"a<b\"", "name") == null);
    try testing.expect(get("name=\"&#0;\"", "name") == null);
    try testing.expect(get("name=\"&#X41;\"", "name") == null);
    try testing.expect(get("name=\"&nbsp;\"", "name") == null);
    try testing.expect(get("\x0Cname=\"x\"", "name") == null);
    try testing.expect(get("other=\"x\"", "name") == null);
    try testing.expect(get("", "name") == null);
    try testing.expect(!get("name='xy'", "name").?.eql("x"));
}
