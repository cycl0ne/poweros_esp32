// SPDX-License-Identifier: MIT
//! `<meta http-equiv=refresh>` (HTML's §4.2.5.3, since 1.75): the first
//! such element of a document with a `content` the shared declarative
//! refresh steps read - seconds, then where to go, the page itself
//! where it names nowhere -, which the library hands its program once
//! the page is laid out (`HPA_Refresh`).
const std = @import("std");
const mem = std.mem;
const ascii = std.ascii;
const tree = @import("../tree.zig");

const Node = tree.Node;

/// What a refresh asks: after how many seconds, and where to - an
/// address as the page wrote it, to be read against its base -, null
/// for the page itself.
pub const Refresh = struct {
    seconds: u32,
    address: ?[]const u8,
};

/// The document's refresh: of its `<meta http-equiv=refresh>` elements
/// - in its head or its body - whose `content` the steps read, the one
/// that waits least, the later of two that wait as long, as Chrome 159
/// schedules them (Blink's `HttpRefreshScheduler::Schedule` keeps one
/// that waits less); null for none.
pub fn of(top: *const Node) ?Refresh {
    var found: ?Refresh = null;
    var at = top.first;
    while (at) |n| : (at = tree.nextInTree(n, top)) {
        if (!tree.isHtml(n, .meta)) continue;
        const equiv = tree.attributeValue(n, "http-equiv") orelse continue;
        if (!ascii.eqlIgnoreCase(mem.trim(u8, equiv, " \t\n\r\x0C"), "refresh")) continue;
        const content = tree.attributeValue(n, "content") orelse continue;
        const r = parse(content) orelse continue;
        if (found) |f| if (f.seconds < r.seconds) continue;
        found = r;
    }
    return found;
}

fn isSpace(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0C;
}

/// The shared declarative refresh steps' reading of `input`; null where
/// they stop without a refresh.
pub fn parse(input: []const u8) ?Refresh {
    var at: usize = 0;
    while (at < input.len and isSpace(input[at])) at += 1;
    var seconds: u64 = 0;
    const digits = at;
    while (at < input.len and ascii.isDigit(input[at])) : (at += 1) {
        seconds = @min(seconds * 10 + (input[at] - '0'), std.math.maxInt(u32));
    }
    if (at == digits and (at >= input.len or input[at] != '.')) return null;
    // Digits and full stops after it are passed over.
    while (at < input.len and (ascii.isDigit(input[at]) or input[at] == '.')) at += 1;
    const time: u32 = @intCast(seconds);
    if (at >= input.len) return .{ .seconds = time, .address = null };
    if (input[at] != ';' and input[at] != ',' and !isSpace(input[at])) return null;
    while (at < input.len and isSpace(input[at])) at += 1;
    if (at < input.len and (input[at] == ';' or input[at] == ',')) at += 1;
    while (at < input.len and isSpace(input[at])) at += 1;
    if (at >= input.len) return .{ .seconds = time, .address = null };
    // `url=` before it, passed over where it is all there; where only a
    // part is, the address is from its start (the steps' "parse").
    const rest = at;
    skip: {
        if (ascii.toLower(input[at]) != 'u') break :skip;
        at += 1;
        if (at >= input.len or ascii.toLower(input[at]) != 'r') {
            at = rest;
            break :skip;
        }
        at += 1;
        if (at >= input.len or ascii.toLower(input[at]) != 'l') {
            at = rest;
            break :skip;
        }
        at += 1;
        while (at < input.len and isSpace(input[at])) at += 1;
        if (at >= input.len or input[at] != '=') {
            at = rest;
            break :skip;
        }
        at += 1;
        while (at < input.len and isSpace(input[at])) at += 1;
    }
    var quote: ?u8 = null;
    if (at < input.len and (input[at] == '\'' or input[at] == '"')) {
        quote = input[at];
        at += 1;
    }
    var address = input[at..];
    // Up to its last quote like the first, as Blink's `ParseHTTPRefresh`
    // reads it (the standard: the first); all of it where there is none.
    if (quote) |q| if (mem.lastIndexOfScalar(u8, address, q)) |end| {
        address = address[0..end];
    };
    return .{ .seconds = time, .address = mem.trim(u8, address, " \t\n\r\x0C") };
}

test "a refresh's content as the standard reads it" {
    const t = std.testing;
    try t.expectEqual(@as(u32, 5), parse("5").?.seconds);
    try t.expect(parse("5").?.address == null);
    try t.expectEqualStrings("a.html", parse("3; url=a.html").?.address.?);
    try t.expectEqualStrings("a.html", parse(" 0 , URL = 'a.html' tail").?.address.?);
    try t.expectEqualStrings("b.html", parse("1;b.html").?.address.?);
    try t.expectEqual(@as(u32, 0), parse(".5; url=x").?.seconds);
    try t.expectEqualStrings("x", parse("2.5 url=x").?.address.?);
    try t.expect(parse("x") == null);
    try t.expect(parse("5x") == null);
    // A part of `url=`: the address from its start (Chrome 159).
    try t.expectEqualStrings("urb.html", parse("1; urb.html").?.address.?);
    try t.expectEqualStrings("url.html", parse("1; url.html").?.address.?);
    // Up to the last quote, as Chrome 159.
    try t.expectEqualStrings("a.html'b.html", parse("1; url='a.html'b.html'").?.address.?);
    try t.expectEqualStrings("b.html", parse("1;url=  b.html  ").?.address.?);
    try t.expect(parse("-1; url=a") == null);
    try t.expect(parse("+1; url=a") == null);
    try t.expect(parse("1e0; url=a") == null);
    try t.expectEqual(@as(u32, 1), parse("1.5.5; url=a").?.seconds);
}

test "of a document's refreshes, the one that waits least, the later of two alike" {
    const t = std.testing;
    const parse_mod = @import("../parse.zig");
    const cases = [_]struct { []const u8, ?[]const u8 }{
        .{ "<meta http-equiv=refresh content='2; url=a'><meta http-equiv=refresh content='1; url=b'>", "b" },
        .{ "<meta http-equiv=refresh content='x'><meta http-equiv=refresh content='1; url=b'>", "b" },
        .{ "<meta http-equiv=refresh content='0.4; url=a'><meta http-equiv=refresh content='0.6; url=b'>", "b" },
        .{ "<p>x<meta http-equiv=refresh content='1; url=c'>", "c" },
        .{ "<meta http-equiv=refresh content=''>", null },
    };
    for (cases) |c| {
        const parsed = try parse_mod.parse(@import("../memory.zig").test_memory, c[0], .{});
        defer parsed.doc.destroy();
        const r = of(parsed.doc.public.node);
        if (c[1]) |want| try t.expectEqualStrings(want, r.?.address.?) else try t.expect(r == null);
    }
}
