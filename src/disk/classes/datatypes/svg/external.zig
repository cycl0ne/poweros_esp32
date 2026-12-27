// SPDX-License-Identifier: MIT
//! The elements of other files an SVG document names (since 1.28):
//! `url(other.svg#id)` paint servers, clip paths, filters and the like,
//! `<use href="other.svg#id">` and a gradient's `href` to another file's,
//! for a document a program gives a fetch hook (`DTA_FetchHook`, read
//! against `DTA_SourceAddress`) - a file shown by itself, an `<iframe>`'s
//! or an `<object>`'s -, as Chrome 159 loads them there. A picture - an
//! `<img>`, a background - gets no hook and loads nothing, as Chrome's.
//!
//! The file's text is written again before it is read (`expand`): each
//! element named copied in a `<defs>` at the end of its root, as
//! `__extN` - N its place among the copies -, its other ids left out,
//! and the addresses that name it written as `#__extN`. A `#` address
//! inside a copy names an element of its own file: another copy. An
//! SVG element's `mask` of another file is an empty mask - nothing of
//! the element shows -, as Chrome 159 draws one. A file of another
//! origin than the document's is not loaded, as Chrome's; an address
//! that leads to nothing is left as written, which names nothing here.
//!
//! **Nothing here trusts the files**: at most `most_files` files, of
//! `most_copies` elements, are read, each looked at through the XML
//! reader's bounds.

const std = @import("std");
const xml = @import("xml.zig");
const mem = std.mem;

/// The most files read for one document, and elements copied from them.
pub const most_files = 16;
pub const most_copies = 64;
/// The longest address of a file read.
pub const most_address = 1023;

/// What the files are had through.
pub const Host = struct {
    context: *anyopaque,
    /// `address` - as the file whose address is `from` writes it, the
    /// part before its `#` - read against `from`, into `into`; its
    /// length, or null for one that leads nowhere.
    resolve: *const fn (context: *anyopaque, address: []const u8, from: []const u8, into: *[most_address + 1]u8) ?usize,
    /// The bytes of the file at a resolved address, NUL-ended; null
    /// where they cannot be had. The host's until `release`.
    fetch: *const fn (context: *anyopaque, address: [*:0]const u8) ?[]const u8,
    release: *const fn (context: *anyopaque, bytes: []const u8) void,
    alloc: *const fn (context: *anyopaque, size: usize) ?[*]u8,
    free: *const fn (context: *anyopaque, memory: [*]u8) void,
};

const File = struct {
    address: [most_address + 1]u8 = undefined,
    len: usize = 0,
    bytes: ?[]const u8 = null,

    fn name(f: *const File) []const u8 {
        return f.address[0..f.len];
    }
};

const Copy = struct { file: u8, start: usize, end: usize };

/// A text grown in the host's memory.
const Text = struct {
    host: *const Host,
    data: ?[*]u8 = null,
    len: usize = 0,
    room: usize = 0,
    failed: bool = false,

    fn add(t: *Text, bytes: []const u8) void {
        if (t.failed or bytes.len == 0) return;
        if (t.len + bytes.len > t.room) {
            const room = @max(t.room * 2, t.len + bytes.len, 4096);
            const grown = t.host.alloc(t.host.context, room) orelse {
                t.failed = true;
                return;
            };
            if (t.data) |old| {
                @memcpy(grown[0..t.len], old[0..t.len]);
                t.host.free(t.host.context, old);
            }
            t.data = grown;
            t.room = room;
        }
        @memcpy(t.data.?[t.len..][0..bytes.len], bytes);
        t.len += bytes.len;
    }

    fn number(t: *Text, n: usize) void {
        var room: [20]u8 = undefined;
        t.add(std.fmt.bufPrint(&room, "{d}", .{n}) catch unreachable);
    }

    fn slice(t: *const Text) []u8 {
        return if (t.data) |d| d[0..t.len] else &.{};
    }

    fn deinit(t: *Text) void {
        if (t.data) |d| t.host.free(t.host.context, d);
        t.* = .{ .host = t.host };
    }
};

/// The id of the empty `<mask>` an SVG element's `mask` of another file
/// names.
pub const nothing_mask = "__ext_nothing";

/// What `expand` keeps as it goes: in the host's memory, not on a stack.
pub const Expander = struct {
    host: Host,
    /// The document's own address.
    source: []const u8,
    files: [most_files]File = undefined,
    file_count: usize = 0,
    copies: [most_copies]Copy = undefined,
    copy_count: usize = 0,
    nothing_mask: bool = false,

    fn deinit(e: *Expander) void {
        for (e.files[0..e.file_count]) |f| {
            if (f.bytes) |b| e.host.release(e.host.context, b);
        }
        e.file_count = 0;
    }

    /// The file `address` names, as the file `from` writes it - null:
    /// the document -, read the first time; null where it is none, of
    /// another origin, or there are too many.
    fn fileOf(e: *Expander, address: []const u8, from: ?u8) ?u8 {
        const against = if (from) |f| e.files[f].name() else e.source;
        var room: [most_address + 1]u8 = undefined;
        const len = e.host.resolve(e.host.context, address, against, &room) orelse return null;
        const resolved = room[0..len];
        for (e.files[0..e.file_count], 0..) |*f, i| {
            if (mem.eql(u8, f.name(), resolved)) return if (f.bytes != null) @intCast(i) else null;
        }
        if (!sameOrigin(e.source, resolved)) return null;
        if (e.file_count == most_files) return null;
        const f = &e.files[e.file_count];
        f.* = .{};
        @memcpy(f.address[0..len], resolved);
        f.address[len] = 0;
        f.len = len;
        f.bytes = e.host.fetch(e.host.context, f.address[0..len :0]);
        e.file_count += 1;
        return if (f.bytes != null) @intCast(e.file_count - 1) else null;
    }

    /// The copy of the element `url` names - as the file `from` writes
    /// it, null the document -, made the first time; null for none.
    fn copyOf(e: *Expander, url: []const u8, from: ?u8) ?usize {
        const text = trim(url);
        const hash = mem.lastIndexOfScalar(u8, text, '#') orelse return null;
        const id = text[hash + 1 ..];
        if (id.len == 0) return null;
        const file = if (hash == 0) (from orelse return null) else (e.fileOf(text[0..hash], from) orelse return null);
        const bytes = e.files[file].bytes orelse return null;
        const range = elementById(bytes, id) orelse return null;
        for (e.copies[0..e.copy_count], 0..) |c, i| {
            if (c.file == file and c.start == range[0]) return i;
        }
        if (e.copy_count == most_copies) return null;
        e.copies[e.copy_count] = .{ .file = file, .start = range[0], .end = range[1] };
        e.copy_count += 1;
        return e.copy_count - 1;
    }

    /// Whether `url` names an element of another file - in a copy, any
    /// element.
    fn isForeign(url: []const u8, from: ?u8) bool {
        const text = trim(url);
        const hash = mem.lastIndexOfScalar(u8, text, '#') orelse return false;
        if (hash + 1 >= text.len) return false;
        return from != null or hash > 0;
    }

    /// `text[start..end]` written into `out`, its start tags' addresses
    /// of other files' elements those of their copies; for the copy
    /// numbered `copy`, of the file `from`, its root's id `__extN` and
    /// its other ids left out.
    fn write(e: *Expander, out: *Text, text: []const u8, start: usize, end: usize, copy: ?usize, from: ?u8) void {
        var r = xml.Reader{ .text = @constCast(text[0..end]), .at = start };
        var copied = start;
        var root = true;
        while (r.next() catch null) |event| switch (event) {
            .open => |o| {
                // No `<` in a start tag's values: XML has none there.
                const tag = mem.lastIndexOfScalar(u8, text[copied..r.at], '<') orelse continue;
                out.add(text[copied .. copied + tag]);
                e.writeTag(out, o.name, o.attributes, o.empty, if (root) copy else null, copy != null, from);
                root = false;
                copied = r.at;
            },
            else => {},
        };
        out.add(text[copied..end]);
    }

    fn writeTag(e: *Expander, out: *Text, name: []const u8, attributes: []u8, empty: bool, root_of: ?usize, in_copy: bool, from: ?u8) void {
        out.add("<");
        out.add(name);
        const local = if (mem.lastIndexOfScalar(u8, name, ':')) |colon| name[colon + 1 ..] else name;
        var a = xml.Attributes{ .text = attributes };
        while (true) {
            const at = a.next() catch {
                // Written as it was from there on.
                out.add(" ");
                out.add(attributes[a.at..]);
                break;
            } orelse break;
            if (in_copy and mem.eql(u8, at.name, "id")) {
                if (root_of) |n| {
                    out.add(" id=\"__ext");
                    out.number(n);
                    out.add("\"");
                }
                continue;
            }
            // The quote it was written in: the value may hold the other.
            const quote = (at.value.ptr - 1)[0..1];
            out.add(" ");
            out.add(at.name);
            out.add("=");
            out.add(quote);
            e.writeValue(out, at.name, local, at.value, from);
            out.add(quote);
        }
        out.add(if (empty) "/>" else ">");
    }

    fn writeValue(e: *Expander, out: *Text, name: []const u8, element: []const u8, value: []const u8, from: ?u8) void {
        if (mem.eql(u8, name, "href") or mem.eql(u8, name, "xlink:href")) {
            // A picture's, a link's and a script's address are files of
            // their own, not elements.
            const files = mem.eql(u8, element, "image") or mem.eql(u8, element, "a") or
                mem.eql(u8, element, "feImage") or mem.eql(u8, element, "script");
            if (!files and isForeign(value, from)) {
                if (e.copyOf(value, from)) |n| {
                    out.add("#__ext");
                    out.number(n);
                    return;
                }
            }
            return out.add(value);
        }
        var done: usize = 0;
        var at: usize = 0;
        while (mem.indexOfPos(u8, value, at, "url(")) |start| {
            const end = mem.indexOfScalarPos(u8, value, start, ')') orelse break;
            at = end;
            const inside = trimQuotes(value[start + 4 .. end]);
            if (!isForeign(inside, from)) continue;
            if (from == null and mem.eql(u8, name, "mask")) {
                out.add(value[done..start]);
                e.nothing_mask = true;
                out.add("url(#" ++ nothing_mask ++ ")");
            } else if (e.copyOf(inside, from)) |n| {
                out.add(value[done..start]);
                out.add("url(#__ext");
                out.number(n);
                out.add(")");
            } else continue;
            done = end + 1;
        }
        out.add(value[done..]);
    }
};

/// `text` - the file at `source` - with the elements of other files it
/// names copied in, in the host's memory (`Host.free` gives it back);
/// null where it names none that could be had, or there is no memory:
/// the text is read as it is. `e` is the host's memory for the work.
pub fn expand(e: *Expander, text: []const u8) ?[]u8 {
    defer e.deinit();
    var main = Text{ .host = &e.host };
    e.write(&main, text, 0, text.len, null, null);
    if (main.failed or (e.copy_count == 0 and !e.nothing_mask)) {
        main.deinit();
        return null;
    }
    var defs = Text{ .host = &e.host };
    defer defs.deinit();
    defs.add("<defs>");
    var i: usize = 0;
    while (i < e.copy_count) : (i += 1) {
        const c = e.copies[i];
        e.write(&defs, e.files[c.file].bytes.?, c.start, c.end, i, c.file);
    }
    if (e.nothing_mask) defs.add("<mask id=\"" ++ nothing_mask ++ "\"/>");
    defs.add("</defs>");
    // Before the root's end tag: the last.
    const written = main.slice();
    const close = mem.lastIndexOf(u8, written, "</") orelse {
        main.deinit();
        return null;
    };
    var whole = Text{ .host = &e.host };
    whole.add(written[0..close]);
    whole.add(defs.slice());
    whole.add(written[close..]);
    main.deinit();
    if (whole.failed or defs.failed) {
        whole.deinit();
        return null;
    }
    return whole.slice();
}

/// Where the element whose id is `id` is in `bytes`: its start tag's
/// `<` and the end of its end tag; null for none.
pub fn elementById(bytes: []const u8, id: []const u8) ?[2]usize {
    var r = xml.Reader{ .text = @constCast(bytes) };
    while (r.next() catch null) |event| {
        const o = switch (event) {
            .open => |o| o,
            else => continue,
        };
        var a = xml.Attributes{ .text = o.attributes };
        const found = while (a.next() catch null) |at| {
            if (mem.eql(u8, at.name, "id") and mem.eql(u8, at.value, id)) break true;
        } else false;
        if (!found) continue;
        const start = mem.lastIndexOfScalar(u8, bytes[0..r.at], '<') orelse return null;
        if (o.empty) return .{ start, r.at };
        var depth: usize = 1;
        while (r.next() catch null) |inner| switch (inner) {
            .open => |i| {
                if (!i.empty) depth += 1;
            },
            .close => {
                depth -= 1;
                if (depth == 0) return .{ start, r.at };
            },
            .text => {},
        };
        return null;
    }
    return null;
}

/// The scheme and host of an address, up to the path after `://`;
/// empty for a file's name.
fn originOf(address: []const u8) []const u8 {
    const at = mem.indexOf(u8, address, "://") orelse return "";
    const path = mem.indexOfScalarPos(u8, address, at + 3, '/') orelse address.len;
    return address[0..path];
}

/// Whether a file at `address` may be read for the document at `own`:
/// one origin - a `data:` address the document's, as Chrome's.
pub fn sameOrigin(own: []const u8, address: []const u8) bool {
    if (mem.startsWith(u8, address, "data:")) return true;
    return std.ascii.eqlIgnoreCase(originOf(own), originOf(address));
}

fn trim(text: []const u8) []const u8 {
    return mem.trim(u8, text, " \t\n\r\x0C");
}

fn trimQuotes(text: []const u8) []const u8 {
    return mem.trim(u8, text, " \t\n\r\x0C\"'");
}
