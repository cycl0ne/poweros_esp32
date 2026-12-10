// SPDX-License-Identifier: MIT
//! Where an address written on a page leads, read against where the page
//! came from: a link's `href`, a picture's `src`, a style sheet's
//! `url()`. MultiView's links and html.library's addresses are read here
//! alike.
//!
//! A page came from a file or from the web, and an address on it is read
//! against that: `#name` is a place on the page itself; an address with
//! `http:` or `https:` in front is on the web wherever it is written;
//! anything else is beside the page - on the web, read as a browser
//! reads it against the page's own address; on a disk, a file named as a
//! path is, from the drawer the page is in, `..` its parent and a leading
//! `/` the root of its volume. What follows a `#` names a place on what
//! it leads to.
//!
//! An address on the web comes out as a browser writes it, so it can go
//! to a server as it is: its scheme and host in small letters and the
//! scheme's own port left out, a `\` read as a `/`, `.` and `..` - also
//! written `%2e` - taken out of its path, and a space, a control
//! character, a quotation mark, `<`, `>` and every byte past ASCII
//! written as `%` and two hex digits. Tabs and line breaks are dropped
//! from anything written, and spaces and control characters around it.
//! A file's name has its escapes undone, as a name on a disk is written.
//!
//! An address of another kind - a mail address, a script, a telephone
//! number, `data:` - leads nowhere this module goes. Nothing here touches
//! the network or the disk.

const utility = @import("../utility/utility.zig");
const UtilityBase = @import("../../interface/utility.zig").UtilityBase;

/// How long a file's name or an address may be.
pub const location_most = 1023;

/// Where a page came from: a file's name, or an address on the web.
pub const Location = struct {
    text: [location_most + 1]u8 = @splat(0),
    len: usize = 0,
    web: bool = false,

    pub fn slice(where: *const Location) []const u8 {
        return where.text[0..where.len];
    }

    /// The name, ending in a NUL.
    pub fn name(where: *const Location) [*:0]const u8 {
        return @ptrCast(&where.text);
    }

    /// `text` taken, and whether it is an address on the web. False, and
    /// nothing taken, when it is too long.
    pub fn take(where: *Location, text: []const u8) bool {
        if (text.len > location_most) return false;
        @memcpy(where.text[0..text.len], text);
        where.text[text.len] = 0;
        where.len = text.len;
        where.web = isWeb(text);
        return true;
    }

    pub fn same(a: *const Location, b: *const Location) bool {
        return a.web == b.web and equal(a.slice(), b.slice());
    }

    /// Bytes added at the end. False when there is no room for them.
    fn add(where: *Location, bytes: []const u8) bool {
        if (where.len + bytes.len > location_most) return false;
        @memcpy(where.text[where.len..][0..bytes.len], bytes);
        where.len += bytes.len;
        where.text[where.len] = 0;
        return true;
    }

    fn cut(where: *Location, length: usize) void {
        where.len = length;
        where.text[length] = 0;
    }
};

/// What an address comes to.
pub const Target = union(enum) {
    /// A place on the page itself, by its name; empty for its top.
    here: []const u8,
    /// Somewhere else, written where the caller said, and the place on
    /// it to go to - empty for none.
    there: []const u8,
    /// Somewhere this module does not lead, and why.
    nowhere: Nowhere,
};

/// Why an address leads nowhere.
pub const Nowhere = enum {
    /// It is a kind of address this module does not lead to: a mail
    /// address, a script, a telephone number, `data:`.
    kind,
    /// It is too long to be followed, or not written as an address is.
    unreadable,
};

/// Where `link`, written on the page that came from `from`, leads. What
/// it leads to is written into `into`; a place's name is a part of
/// `link`, as it is written there.
pub fn resolve(ub: *UtilityBase, from: *const Location, link: []const u8, into: *Location) Target {
    const trimmed = trim(link);
    const hash = indexOf(trimmed, '#') orelse trimmed.len;
    const place = if (hash < trimmed.len) trimmed[hash + 1 ..] else trimmed[trimmed.len..];
    // The address without its tabs and line breaks.
    var kept: [location_most + 1]u8 = undefined;
    var length: usize = 0;
    for (trimmed[0..hash]) |byte| {
        if (byte == '\t' or byte == '\n' or byte == '\r') continue;
        if (length == kept.len) return .{ .nowhere = .unreadable };
        kept[length] = byte;
        length += 1;
    }
    const reference = kept[0..length];
    if (reference.len == 0) return .{ .here = place };

    into.* = .{};
    if (schemeOf(reference)) |scheme| {
        if (isSpecial(scheme)) {
            const rest = reference[scheme.len + 1 ..];
            // `http:x` on a page of the same scheme is beside it; with
            // another scheme, or slashes after it, a host's name follows.
            const relative = from.web and !(rest.len >= 2 and isSlash(rest[0]) and isSlash(rest[1])) and
                equalCase(scheme, schemeOf(from.slice()) orelse "");
            const done = if (relative) onTheWeb(from.slice(), rest, into) else absolute(scheme, rest, into);
            return if (done) .{ .there = place } else .{ .nowhere = .unreadable };
        }
        // On the web anything else is not a page; on a disk a name with
        // a colon is a file on a volume, unless it is one of the kinds
        // of address no volume is called.
        if (from.web or isNotVolume(scheme)) return .{ .nowhere = .kind };
        return if (fileName(ub, "", reference, into)) .{ .there = place } else .{ .nowhere = .unreadable };
    }
    if (from.web) {
        return if (onTheWeb(from.slice(), reference, into)) .{ .there = place } else .{ .nowhere = .unreadable };
    }
    return if (fileName(ub, from.slice(), reference, into)) .{ .there = place } else .{ .nowhere = .unreadable };
}

/// Whether `text` is an address on the web.
pub fn isWeb(text: []const u8) bool {
    const scheme = schemeOf(text) orelse return false;
    if (!isSpecial(scheme)) return false;
    return text.len > scheme.len + 3 and text[scheme.len + 1] == '/' and text[scheme.len + 2] == '/';
}

/// What the page at `address` on the web would be called as a file: the
/// last part of its path, its escapes undone - `README.md` of
/// `https://host/a/README.md?plain=1`.
/// Empty when its path ends in a `/` or has nothing in it, or the part
/// is not written as an address's is. Written into `into`, with a NUL
/// after it.
pub fn fileOf(ub: *UtilityBase, address: []const u8, into: []u8) [:0]const u8 {
    into[0] = 0;
    const nothing = into[0..0 :0];
    const scheme = schemeOf(address) orelse return nothing;
    var at = scheme.len + 1;
    if (startsWith(address[at..], "//")) at += 2;
    while (at < address.len and address[at] != '/' and address[at] != '?' and address[at] != '#') at += 1;
    var end = at;
    while (end < address.len and address[end] != '?' and address[end] != '#') end += 1;
    const path = address[at..end];
    const slash = lastIndexOf(path, '/') orelse return nothing;
    const part = path[slash + 1 ..];
    if (part.len == 0) return nothing;
    const room = into.len - 1;
    const length = ub.DecodeUrl(part.ptr, part.len, into.ptr, room);
    if (length == utility.URL_BROKEN or length > room) return nothing;
    into[length] = 0;
    return into[0..length :0];
}

// --- on the web ---------------------------------------------------------------

/// An address of `scheme` with no page to be read against: `rest` is what
/// follows the scheme's colon, the slashes before its host's name
/// however many.
fn absolute(scheme: []const u8, rest: []const u8, into: *Location) bool {
    var at: usize = 0;
    while (at < rest.len and isSlash(rest[at])) at += 1;
    var end = at;
    while (end < rest.len and !isSlash(rest[end]) and rest[end] != '?') end += 1;
    if (end == at) return false;
    const path_end = indexOf(rest[end..], '?') orelse rest.len - end;
    into.web = true;
    if (!addAuthority(into, scheme, rest[at..end])) return false;
    const path_from = into.len;
    const path = rest[end..][0..path_end];
    if (!(if (path.len == 0) into.add("/") else addEscaped(into, path, .path))) return false;
    removeDots(into, path_from);
    return addEscaped(into, rest[end + path_end ..], .query);
}

/// `reference` read against the page at `base`, as a browser reads it;
/// nothing is the page itself.
fn onTheWeb(base: []const u8, reference: []const u8, into: *Location) bool {
    const scheme_end = indexOf(base, ':') orelse return false;
    const authority_start = scheme_end + 3;
    if (authority_start > base.len) return false;
    var authority_end = authority_start;
    while (authority_end < base.len and base[authority_end] != '/' and base[authority_end] != '?' and base[authority_end] != '#') authority_end += 1;
    var path_end = authority_end;
    while (path_end < base.len and base[path_end] != '?' and base[path_end] != '#') path_end += 1;
    const scheme = base[0..scheme_end];

    if (reference.len >= 2 and isSlash(reference[0]) and isSlash(reference[1])) return absolute(scheme, reference, into);
    into.web = true;
    if (!addAuthority(into, scheme, base[authority_start..authority_end])) return false;
    const path_from = into.len;
    if (reference.len == 0 or reference[0] == '?') {
        const path = base[authority_end..path_end];
        const query_end = indexOf(base[path_end..], '#') orelse base.len - path_end;
        const query = if (reference.len == 0) base[path_end..][0..query_end] else reference;
        return (if (path.len == 0) into.add("/") else into.add(path)) and addEscaped(into, query, .query);
    }
    const query = indexOf(reference, '?') orelse reference.len;
    if (!isSlash(reference[0])) {
        // The base's drawer - its path up to its last `/` - and the
        // reference after it.
        const path = base[authority_end..path_end];
        const last = lastIndexOf(path, '/');
        if (last) |slash| {
            if (!into.add(path[0 .. slash + 1])) return false;
        } else if (!into.add("/")) return false;
    }
    if (!addEscaped(into, reference[0..query], .path)) return false;
    removeDots(into, path_from);
    return addEscaped(into, reference[query..], .query);
}

/// `scheme://` and `authority`, as a browser writes them: in small
/// letters but for a user's name and password, and the scheme's own port
/// left out. False when they do not fit, or the port is no port.
fn addAuthority(into: *Location, scheme: []const u8, authority: []const u8) bool {
    var small: [8]u8 = undefined;
    if (scheme.len > small.len) return false;
    if (!into.add(lowered(scheme, &small)) or !into.add("://")) return false;
    const at = if (lastIndexOf(authority, '@')) |sign| sign + 1 else 0;
    if (!into.add(authority[0..at])) return false;
    // The host runs to the colon before the port: one after the `]` of
    // an IPv6 address.
    const host_from = at;
    var host_end = authority.len;
    const after_bracket = if (indexOf(authority[host_from..], ']')) |bracket| host_from + bracket + 1 else host_from;
    if (indexOf(authority[after_bracket..], ':')) |colon| host_end = after_bracket + colon;
    if (host_end == host_from) return false;
    for (authority[host_from..host_end]) |byte| {
        const folded = if (byte >= 'A' and byte <= 'Z') byte + 32 else byte;
        if (!into.add(&.{folded})) return false;
    }
    if (host_end == authority.len) return true;
    const digits = authority[host_end + 1 ..];
    var port: u32 = 0;
    for (digits) |digit| {
        if (digit < '0' or digit > '9') return false;
        port = port * 10 + (digit - '0');
        if (port > 65535) return false;
    }
    if (digits.len == 0) return true;
    const own: u32 = if (sameCase(scheme, "https")) 443 else 80;
    if (port == own) return true;
    var written: [6]u8 = undefined;
    var n: usize = written.len;
    var left = port;
    while (true) {
        n -= 1;
        written[n] = @intCast('0' + left % 10);
        left /= 10;
        if (left == 0) break;
    }
    n -= 1;
    written[n] = ':';
    return into.add(written[n..]);
}

/// Which bytes a part of an address has escaped.
const Part = enum { path, query };

/// `bytes` added with the bytes a browser escapes in that part escaped:
/// controls, the space, `"`, `<`, `>` and bytes past ASCII in both,
/// `` ` ``, `{` and `}` in a path, `'` in a query. A `\` in a path is a
/// `/`.
fn addEscaped(into: *Location, bytes: []const u8, part: Part) bool {
    const hex = "0123456789ABCDEF";
    for (bytes) |byte| {
        const char = if (byte == '\\' and part == .path) '/' else byte;
        const escaped = char <= 0x20 or char >= 0x7F or switch (char) {
            '"', '<', '>' => true,
            '`', '{', '}' => part == .path,
            '\'' => part == .query,
            else => false,
        };
        const added = if (escaped) into.add(&.{ '%', hex[char >> 4], hex[char & 15] }) else into.add(&.{char});
        if (!added) return false;
    }
    return true;
}

/// `.` and `..` taken out of the path that starts at `from` in `into`,
/// as an address's path is read: `a/./b` is `a/b`, `a/b/../c` is `a/c`,
/// a `.` may be written `%2e`, and `..` never goes above the top.
fn removeDots(into: *Location, from: usize) void {
    var read = from;
    var write = from;
    const end = into.len;
    const text = &into.text;
    while (read < end) {
        // One segment: its `/`, then up to the next.
        var stop = read + 1;
        while (stop < end and text[stop] != '/') stop += 1;
        const segment = text[read + 1 .. stop];
        const last = stop >= end;
        const one = equal(segment, ".") or sameCase(segment, "%2e");
        const two = equal(segment, "..") or sameCase(segment, ".%2e") or sameCase(segment, "%2e.") or sameCase(segment, "%2e%2e");
        if (one or two) {
            if (two) {
                // Back over the segment before, and its `/`.
                while (write > from and text[write - 1] != '/') write -= 1;
                if (write > from) write -= 1;
            }
            // A path that ends in one ends in a drawer.
            if (last) {
                text[write] = '/';
                write += 1;
            }
        } else {
            text[write] = '/';
            write += 1;
            for (segment) |byte| {
                text[write] = byte;
                write += 1;
            }
        }
        read = stop;
    }
    if (write == from) {
        text[write] = '/';
        write += 1;
    }
    into.cut(write);
}

// --- on a disk -----------------------------------------------------------------

/// `reference` - a path as a link writes it, `%` escapes and all - as a
/// file's name, read from the drawer the file `base` is in.
fn fileName(ub: *UtilityBase, base: []const u8, reference: []const u8, into: *Location) bool {
    // Its query is nothing to a file, and its escapes are UTF-8's bytes,
    // as a name on the disk has them.
    const path_only = reference[0 .. indexOf(reference, '?') orelse reference.len];
    var decoded: [location_most + 1]u8 = undefined;
    const length = ub.DecodeUrl(path_only.ptr, path_only.len, &decoded, decoded.len);
    if (length == utility.URL_BROKEN or length > decoded.len) return false;
    const path = decoded[0..length];

    into.web = false;
    if (indexOf(path, ':') != null) return into.add(path);
    var rest = path;
    if (rest.len > 0 and rest[0] == '/') {
        // The root of the base's volume, or of the one the program is on.
        const colon = indexOf(base, ':');
        if (!into.add(if (colon) |at| base[0 .. at + 1] else ":")) return false;
        while (rest.len > 0 and rest[0] == '/') rest = rest[1..];
    } else {
        // The drawer the base is in: up to its last `/` or `:`.
        var drawer = base.len;
        while (drawer > 0 and base[drawer - 1] != '/' and base[drawer - 1] != ':') drawer -= 1;
        if (!into.add(base[0..drawer])) return false;
    }
    while (rest.len > 0) {
        const slash = indexOf(rest, '/');
        const segment = rest[0 .. slash orelse rest.len];
        rest = if (slash) |at| rest[at + 1 ..] else rest[rest.len..];
        if (segment.len == 0 or equal(segment, ".")) continue;
        if (equal(segment, "..")) {
            if (!up(into)) return false;
            continue;
        }
        if (!into.add(segment)) return false;
        if (slash != null and !into.add("/")) return false;
    }
    return into.len > 0;
}

/// The drawer above the one `into` names. A volume's root has none; from
/// the current drawer, or from above it, it is one more `/` in front.
fn up(into: *Location) bool {
    const text = into.slice();
    if (text.len == 0 or (text[text.len - 1] == '/' and (text.len == 1 or text[text.len - 2] == '/'))) return into.add("/");
    if (text[text.len - 1] == ':') return true;
    var at = text.len;
    if (text[at - 1] == '/') at -= 1;
    while (at > 0 and text[at - 1] != '/' and text[at - 1] != ':') at -= 1;
    into.cut(at);
    return true;
}

// --- reading an address ----------------------------------------------------------

/// The scheme in front of an address - `http` of `http://...` - or null
/// when it has none: a name, then `:`, before any `/`, `?` or `#`.
fn schemeOf(text: []const u8) ?[]const u8 {
    if (text.len == 0 or !isLetter(text[0])) return null;
    for (text, 0..) |char, at| {
        if (char == ':') return if (at > 0) text[0..at] else null;
        if (isLetter(char) or (char >= '0' and char <= '9') or char == '+' or char == '-' or char == '.') continue;
        return null;
    }
    return null;
}

/// Whether a scheme is one of the web's: `http` or `https`, in any case.
fn isSpecial(scheme: []const u8) bool {
    return sameCase(scheme, "http") or sameCase(scheme, "https");
}

/// The kinds of address no volume is called: they lead nowhere this
/// module goes, from a page on a disk too.
fn isNotVolume(scheme: []const u8) bool {
    const kinds = [_][]const u8{ "mailto", "javascript", "tel", "sms", "data", "ftp", "file", "news", "irc", "about", "ssh", "git", "blob", "ws", "wss" };
    for (kinds) |kind| {
        if (sameCase(scheme, kind)) return true;
    }
    return false;
}

/// A `/`, or a `\`, which a browser reads as one in an address on the
/// web.
fn isSlash(char: u8) bool {
    return char == '/' or char == '\\';
}

/// `text` in small letters, in `into` when it fits and as it is when it
/// does not.
fn lowered(text: []const u8, into: []u8) []const u8 {
    if (text.len > into.len) return text;
    for (text, 0..) |char, at| into[at] = if (char >= 'A' and char <= 'Z') char + 32 else char;
    return into[0..text.len];
}

fn trim(text: []const u8) []const u8 {
    var first: usize = 0;
    var last = text.len;
    while (first < last and text[first] <= ' ') first += 1;
    while (last > first and text[last - 1] <= ' ') last -= 1;
    return text[first..last];
}

fn isLetter(char: u8) bool {
    return (char >= 'a' and char <= 'z') or (char >= 'A' and char <= 'Z');
}

fn indexOf(text: []const u8, wanted: u8) ?usize {
    for (text, 0..) |char, at| {
        if (char == wanted) return at;
    }
    return null;
}

fn lastIndexOf(text: []const u8, wanted: u8) ?usize {
    var at = text.len;
    while (at > 0) {
        at -= 1;
        if (text[at] == wanted) return at;
    }
    return null;
}

fn startsWith(text: []const u8, start: []const u8) bool {
    return text.len >= start.len and equal(text[0..start.len], start);
}

fn equal(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        if (x != y) return false;
    }
    return true;
}

/// Whether `a` and `b` are the same, their letters' case aside.
fn equalCase(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        const folded_x = if (x >= 'A' and x <= 'Z') x + 32 else x;
        const folded_y = if (y >= 'A' and y <= 'Z') y + 32 else y;
        if (folded_x != folded_y) return false;
    }
    return true;
}

/// Whether `text` is `lower`, its letters' case aside.
fn sameCase(text: []const u8, lower: []const u8) bool {
    if (text.len != lower.len) return false;
    for (text, lower) |char, want| {
        const folded = if (char >= 'A' and char <= 'Z') char + 32 else char;
        if (folded != want) return false;
    }
    return true;
}
