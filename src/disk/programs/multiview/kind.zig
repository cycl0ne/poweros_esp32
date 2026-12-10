// SPDX-License-Identifier: MIT
//! What a page fetched from the web is: what its server says it is, as a
//! browser takes it (since 1.15).
//!
//! datatypes.library knows bytes in memory by a name and by what they
//! hold: the descriptors whose pattern the name matches are tried first,
//! then the bytes alone. A browser goes by the answer's media type
//! (`Content-Type`) instead, and looks at the bytes only where there is
//! none, or one that says nothing. The two are joined here by the name
//! the bytes are given:
//!
//! - A type that says what they are names them with the ending its
//!   descriptor knows: GitHub's page at `.../README.md`, `text/html`, is
//!   `README.html`, a page.
//! - A picture's, a sound's or a film's type with no such ending leaves
//!   them without a name, for what they hold to decide.
//! - No type, or one that says nothing - `text/plain`,
//!   `application/octet-stream` - or any other leaves it to the end of
//!   the address, and then to the bytes, as before: a `README.md` from
//!   raw.githubusercontent.com, `text/plain`, is a Markdown document.

const std = @import("std");

/// The longest media type kept; a longer one is taken for none.
pub const most = 63;

/// A media type as an answer gives it, kept once the answer is gone: its
/// type and subtype in lower case, without its parameters and the blanks
/// round it. Empty where there was none, or none that reads as one.
pub const Kind = struct {
    text: [most]u8 = undefined,
    len: u8 = 0,

    /// What a `Content-Type` header says - `text/html; charset=utf-8` is
    /// `text/html` -; null, or what is not `type/subtype`, is none.
    pub fn of(given: ?[*:0]const u8) Kind {
        var kind: Kind = .{};
        const value = given orelse return kind;
        var end: usize = 0;
        while (value[end] != 0 and value[end] != ';') end += 1;
        const essence = std.mem.trim(u8, value[0..end], " \t");
        const slash = std.mem.indexOfScalar(u8, essence, '/') orelse return kind;
        if (slash == 0 or slash + 1 == essence.len or essence.len > most) return kind;
        for (essence, 0..) |byte, k| {
            if (byte == ' ' or byte == '\t' or (byte == '/' and k != slash)) return kind;
            kind.text[k] = std.ascii.toLower(byte);
        }
        kind.len = @intCast(essence.len);
        return kind;
    }

    pub fn slice(kind: *const Kind) []const u8 {
        return kind.text[0..kind.len];
    }
};

/// The ending a descriptor in DEVS:DataTypes knows its files by, for each
/// media type that says what the bytes are.
const endings = [_]struct { kind: []const u8, ending: []const u8 }{
    .{ .kind = "text/html", .ending = "html" },
    .{ .kind = "application/xhtml+xml", .ending = "xhtml" },
    .{ .kind = "text/markdown", .ending = "md" },
    .{ .kind = "text/x-markdown", .ending = "md" },
    .{ .kind = "image/svg+xml", .ending = "svg" },
    .{ .kind = "image/png", .ending = "png" },
    .{ .kind = "image/apng", .ending = "png" },
    .{ .kind = "image/jpeg", .ending = "jpg" },
    .{ .kind = "image/pjpeg", .ending = "jpg" },
    .{ .kind = "image/gif", .ending = "gif" },
    .{ .kind = "image/webp", .ending = "webp" },
    .{ .kind = "image/bmp", .ending = "bmp" },
    .{ .kind = "image/x-ms-bmp", .ending = "bmp" },
    .{ .kind = "image/x-icon", .ending = "ico" },
    .{ .kind = "image/vnd.microsoft.icon", .ending = "ico" },
    .{ .kind = "audio/mpeg", .ending = "mp3" },
    .{ .kind = "audio/aac", .ending = "aac" },
    .{ .kind = "audio/flac", .ending = "flac" },
    .{ .kind = "audio/ogg", .ending = "ogg" },
    .{ .kind = "audio/opus", .ending = "opus" },
    .{ .kind = "application/ogg", .ending = "ogg" },
    .{ .kind = "audio/wav", .ending = "wav" },
    .{ .kind = "audio/x-wav", .ending = "wav" },
    .{ .kind = "audio/mp4", .ending = "m4a" },
    .{ .kind = "audio/webm", .ending = "webm" },
    .{ .kind = "video/webm", .ending = "webm" },
    .{ .kind = "video/mp4", .ending = "mp4" },
    .{ .kind = "video/quicktime", .ending = "mov" },
    .{ .kind = "video/x-matroska", .ending = "mkv" },
};

/// What bytes fetched from the web are called for datatypes.library to
/// know them by, given their media type `kind` (as `Kind` keeps it) and
/// `file`, the end of their address: a name written into `into`, `file`
/// itself, or null for what they hold to decide.
pub fn nameFor(kind: []const u8, file: [:0]const u8, into: []u8) ?[*:0]const u8 {
    for (endings) |known| {
        if (std.mem.eql(u8, kind, known.kind)) return named(file, known.ending, into);
    }
    const typed = for ([_][]const u8{ "image/", "audio/", "video/" }) |top| {
        if (std.mem.startsWith(u8, kind, top)) break true;
    } else false;
    if (typed or file.len == 0) return null;
    return file.ptr;
}

/// `file` with `ending` for its own: as it is where it has it already,
/// else what it is before its last dot and the ending, into `into` -
/// `index` and the ending where there is nothing before it, or too much.
fn named(file: [:0]const u8, ending: []const u8, into: []u8) [*:0]const u8 {
    const dot = std.mem.lastIndexOfScalar(u8, file, '.');
    if (dot) |at| {
        if (std.ascii.eqlIgnoreCase(file[at + 1 ..], ending)) return file.ptr;
    }
    var stem: []const u8 = if (dot) |at| (if (at > 0) file[0..at] else file) else file;
    if (stem.len == 0 or stem.len + 1 + ending.len + 1 > into.len) stem = "index";
    @memcpy(into[0..stem.len], stem);
    into[stem.len] = '.';
    @memcpy(into[stem.len + 1 ..][0..ending.len], ending);
    into[stem.len + 1 + ending.len] = 0;
    return @ptrCast(into.ptr);
}

test "a media type kept as its type and subtype, in lower case" {
    const testing = std.testing;
    try testing.expectEqualStrings("text/html", Kind.of("text/html; charset=utf-8").slice());
    try testing.expectEqualStrings("text/html", Kind.of("  Text/HTML ").slice());
    try testing.expectEqualStrings("application/xhtml+xml", Kind.of("application/xhtml+xml;charset=UTF-8").slice());
    try testing.expectEqualStrings("image/svg+xml", Kind.of("image/svg+xml").slice());
    // None, or not one.
    for ([_]?[*:0]const u8{ null, "", "html", "/html", "text/", "text/html/x", "text /html", ";text/html" }) |given| {
        try testing.expectEqual(@as(u8, 0), Kind.of(given).len);
    }
    try testing.expectEqual(@as(u8, 0), Kind.of("text/" ++ "x" ** most).len);
}

test "the server's type names the bytes; one that says nothing leaves it to the address" {
    const testing = std.testing;
    var into: [64]u8 = undefined;
    // GitHub's page about a Markdown file is a page.
    try testing.expectEqualStrings("README.html", std.mem.span(nameFor("text/html", "README.md", &into).?));
    try testing.expectEqualStrings("index.html", std.mem.span(nameFor("text/html", "", &into).?));
    try testing.expectEqualStrings("page.xhtml", std.mem.span(nameFor("application/xhtml+xml", "page.php", &into).?));
    try testing.expectEqualStrings(".htaccess.html", std.mem.span(nameFor("text/html", ".htaccess", &into).?));
    try testing.expectEqualStrings("logo.svg", std.mem.span(nameFor("image/svg+xml", "logo", &into).?));
    try testing.expectEqualStrings("a.md", std.mem.span(nameFor("text/markdown", "a", &into).?));
    // Named as it should be already: kept as it is.
    const page: [:0]const u8 = "Index.HTML";
    try testing.expectEqual(page.ptr, nameFor("text/html", page, &into).?);
    // Too long for the room: `index`.
    var small: [12]u8 = undefined;
    try testing.expectEqualStrings("index.html", std.mem.span(nameFor("text/html", "a-long-name.md", &small).?));
    // A picture of a kind no descriptor is named for: what it holds decides.
    try testing.expectEqual(@as(?[*:0]const u8, null), nameFor("image/avif", "README.md", &into));
    try testing.expectEqual(@as(?[*:0]const u8, null), nameFor("video/ogg", "film.md", &into));
    // No type, or one that says nothing: the address's end, then the bytes.
    const readme: [:0]const u8 = "README.md";
    for ([_][]const u8{ "", "text/plain", "application/octet-stream", "application/json", "text/css" }) |kind| {
        try testing.expectEqual(readme.ptr, nameFor(kind, readme, &into).?);
        try testing.expectEqual(@as(?[*:0]const u8, null), nameFor(kind, "", &into));
    }
}
