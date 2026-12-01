// SPDX-License-Identifier: MIT
//! Host tests of the SDK's `http.address`: where an address written on
//! a page leads - on the web, on a disk, and on the page itself - as
//! MultiView and html.library read it. utility.library is the ROM's,
//! made on the ROM's exec, for undoing an address's escapes.

const std = @import("std");
const host = @import("host_rom");
const sdk = @import("sdk");
const links = sdk.http.address;
const UtilityBase = sdk.interface.utility.UtilityBase;

const testing = std.testing;

/// Where `link` on the page at `from` leads: the page's name, or `#` and
/// the place's for a place on the page itself, or "nowhere" or
/// "unreadable" and why it leads nowhere.
fn leads(ub: *UtilityBase, from: []const u8, link: []const u8, into: *[2048]u8) ![]const u8 {
    var base = links.Location{};
    try testing.expect(base.take(from));
    var target = links.Location{};
    switch (links.resolve(ub, &base, link, &target)) {
        .here => |place| return std.fmt.bufPrint(into, "#{s}", .{place}),
        .there => |place| {
            if (place.len == 0) return std.fmt.bufPrint(into, "{s}", .{target.slice()});
            return std.fmt.bufPrint(into, "{s} #{s}", .{ target.slice(), place });
        },
        .nowhere => |why| return switch (why) {
            .kind => "nowhere",
            .unreadable => "unreadable",
        },
    }
}

test "links on a page from the web" {
    const rom_ub = try host.utility.setUp();
    defer host.exec.deinit();
    const ub: *UtilityBase = @ptrCast(rom_ub);
    var into: [2048]u8 = undefined;
    const base = "https://en.wikipedia.org/wiki/HTML?x=1#top";
    const cases = [_][2][]const u8{
        .{ "/wiki/XML", "https://en.wikipedia.org/wiki/XML" },
        .{ "Markup#History", "https://en.wikipedia.org/wiki/Markup #History" },
        .{ "../w/index.php?title=HTML&action=edit", "https://en.wikipedia.org/w/index.php?title=HTML&action=edit" },
        .{ "./a/./b/../c", "https://en.wikipedia.org/wiki/a/c" },
        .{ "//de.wikipedia.org/wiki/HTML", "https://de.wikipedia.org/wiki/HTML" },
        .{ "?y=2", "https://en.wikipedia.org/wiki/HTML?y=2" },
        .{ "#cite_note-1", "#cite_note-1" },
        .{ "#", "#" },
        .{ "", "#" },
        .{ " http://example.com ", "http://example.com/" },
        .{ "HTTPS://Example.com/a b", "https://example.com/a%20b" },
        .{ "../../../up", "https://en.wikipedia.org/up" },
        .{ "mailto:someone@example.com", "nowhere" },
        .{ "javascript:void(0)", "nowhere" },
    };
    for (cases) |case| try testing.expectEqualStrings(case[1], try leads(ub, base, case[0], &into));
    try testing.expectEqualStrings("http://host/x", try leads(ub, "http://host", "x", &into));
    try testing.expectEqualStrings("http://host/a/", try leads(ub, "http://host/a/b", ".", &into));
    try host.utility.tearDown(rom_ub);
}

test "addresses on the web are written as a browser writes them" {
    const rom_ub = try host.utility.setUp();
    defer host.exec.deinit();
    const ub: *UtilityBase = @ptrCast(rom_ub);
    var into: [2048]u8 = undefined;
    const base = "http://example.org/foo/bar";
    const cases = [_][2][]const u8{
        // Tabs and line breaks dropped, spaces and controls around it.
        .{ "\t a\nb\r ", "http://example.org/foo/ab" },
        // A `\` is a `/`.
        .{ "\\\\other.host\\x", "http://other.host/x" },
        .{ "..\\baz", "http://example.org/baz" },
        // A `.` written `%2e`.
        .{ "%2e%2E/x/.%2e/y", "http://example.org/y" },
        // Escaped: the space, controls, quotation marks and `<>`, bytes
        // past ASCII; in a path `` ` ``, `{` and `}` too, in a query `'`.
        .{ "a b\"<>`{}?q=1 2'\"", "http://example.org/foo/a%20b%22%3C%3E%60%7B%7D?q=1%202%27%22" },
        .{ "gr\xC3\xBC\xC3\x9Fe", "http://example.org/foo/gr%C3%BC%C3%9Fe" },
        // An escape is kept as it is written.
        .{ "a%20b%zz", "http://example.org/foo/a%20b%zz" },
        // The host in small letters, a user's name as it is, the
        // scheme's own port left out and another kept.
        .{ "HTTP://User@WWW.Example.COM:80/A", "http://User@www.example.com/A" },
        .{ "https://h:443/", "https://h/" },
        .{ "https://h:0080/", "https://h:80/" },
        .{ "http://h:/x", "http://h/x" },
        .{ "http://[::1]:8080/", "http://[::1]:8080/" },
        .{ "http://h:99999/", "unreadable" },
        .{ "http://h:8x/", "unreadable" },
        // `http:` on a page of the same scheme is beside it; slashes
        // after it, or another scheme, and a host follows.
        .{ "http:baz", "http://example.org/foo/baz" },
        .{ "http:/baz", "http://example.org/baz" },
        .{ "HTTP:", "http://example.org/foo/bar" },
        .{ "https:other/x", "https://other/x" },
        .{ "http:///third/y", "http://third/y" },
        .{ "http://", "unreadable" },
        // A host's name alone has the path `/`.
        .{ "//h", "http://h/" },
        .{ "//h?q", "http://h/?q" },
        // More kinds of address no page on the web leads to.
        .{ "data:text/plain,x", "nowhere" },
        .{ "file:///etc/x", "nowhere" },
        .{ "SYS:x", "nowhere" },
    };
    for (cases) |case| try testing.expectEqualStrings(case[1], try leads(ub, base, case[0], &into));
    // The page itself, from a page whose address is not yet as a browser
    // writes it, and its query kept.
    try testing.expectEqualStrings("http://host/a?b", try leads(ub, "HTTP://HOST/a?b#c", "http:", &into));
    // An empty query is kept, as a browser keeps it.
    try testing.expectEqualStrings("http://host/?", try leads(ub, "http://HOST", "?", &into));
    try host.utility.tearDown(rom_ub);
}

test "links on a page from a disk" {
    const rom_ub = try host.utility.setUp();
    defer host.exec.deinit();
    const ub: *UtilityBase = @ptrCast(rom_ub);
    var into: [2048]u8 = undefined;
    const base = "SYS:Tests/datatypes/Page.html";
    const cases = [_][2][]const u8{
        .{ "Reading.md", "SYS:Tests/datatypes/Reading.md" },
        .{ "./sub/x.html#part", "SYS:Tests/datatypes/sub/x.html #part" },
        .{ "../Readme", "SYS:Tests/Readme" },
        .{ "../../../top", "SYS:top" },
        .{ "/Docs/a%20b.html?q=1", "SYS:Docs/a b.html" },
        .{ "Gr%C3%BC%C3%9Fe.html", "Gr\xC3\xBC\xC3\x9Fe.html" },
        .{ "RAM:other.html", "RAM:other.html" },
        .{ "https://example.com/", "https://example.com/" },
        .{ "mailto:x@y", "nowhere" },
        .{ "#anchor", "#anchor" },
        .{ "broken%ZZ.html", "unreadable" },
    };
    for (cases[0..5]) |case| try testing.expectEqualStrings(case[1], try leads(ub, base, case[0], &into));
    try testing.expectEqualStrings("SYS:Tests/datatypes/Gr\xC3\xBC\xC3\x9Fe.html", try leads(ub, base, cases[5][0], &into));
    for (cases[6..]) |case| try testing.expectEqualStrings(case[1], try leads(ub, base, case[0], &into));
    // From a name relative to the current drawer.
    try testing.expectEqualStrings("b.html", try leads(ub, "a.html", "b.html", &into));
    try testing.expectEqualStrings("/b.html", try leads(ub, "a.html", "../b.html", &into));
    try testing.expectEqualStrings("//b.html", try leads(ub, "/a.html", "../b.html", &into));
    try testing.expectEqualStrings(":b.html", try leads(ub, "a.html", "/b.html", &into));
    // A link that would make a name too long.
    try testing.expectEqualStrings("unreadable", try leads(ub, base, "x" ** links.location_most, &into));
    try host.utility.tearDown(rom_ub);
}

test "what a page on the web would be called as a file" {
    const rom_ub = try host.utility.setUp();
    defer host.exec.deinit();
    const ub: *UtilityBase = @ptrCast(rom_ub);
    var into: [64]u8 = undefined;
    const cases = [_][2][]const u8{
        .{ "https://github.com/a/b/blob/main/README.md", "README.md" },
        .{ "https://host/raw/Notes.markdown?plain=1#top", "Notes.markdown" },
        .{ "https://en.wikipedia.org/wiki/HTML", "HTML" },
        .{ "http://host/Gr%C3%BC%C3%9Fe.md", "Gr\xC3\xBC\xC3\x9Fe.md" },
        .{ "http://host/drawer/", "" },
        .{ "http://host", "" },
        .{ "http://host?q=/x.md", "" },
        .{ "http://host/%ZZ.md", "" },
    };
    for (cases) |case| try testing.expectEqualStrings(case[1], links.fileOf(ub, case[0], &into));
    var small: [4]u8 = undefined;
    try testing.expectEqualStrings("", links.fileOf(ub, "http://host/long.md", &small));
    try host.utility.tearDown(rom_ub);
}

test "a location knows the web from a disk" {
    var where = links.Location{};
    try testing.expect(where.take("https://example.com/x"));
    try testing.expect(where.web);
    try testing.expect(where.take("SYS:x"));
    try testing.expect(!where.web);
    try testing.expect(!links.isWeb("http:x"));
    try testing.expect(!where.take("x" ** (links.location_most + 1)));
}
