// SPDX-License-Identifier: MPL-2.0
//! The SVG documents of other files a page's `url()`s name (since 1.79):
//! a `clip-path`, `mask`, `mask-image`, `filter`, `fill` or `stroke` of
//! `url(other.svg#id)` - and `<use href="other.svg#id">` - uses the
//! element of that id in that file, as Chrome 159 does. Each file is
//! fetched through the page's own fetch (`page.Fetch`) the first time
//! one names it, read as XML, and kept with the page until it goes;
//! one that cannot be had is not asked for again.
//!
//! A file of another origin than the page's is not used, as Chrome
//! 159 loads none for these. An SVG file shown as a picture - `<img>`,
//! a background - loads nothing (svg.datatype, as Chrome).

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("../tree.zig");
const parse_mod = @import("../parse.zig");
const page_mod = @import("page.zig");

const Node = tree.Node;
const Doc = tree.Doc;

/// So many files at most a page keeps.
pub const most_files = 32;

pub const Documents = struct {
    memory: ?Memory = null,
    fetch: ?page_mod.Fetch = null,
    /// What the addresses are read against: the page's `<base>`.
    base: ?[]const u8 = null,
    entries: List(Entry) = .{},

    const Entry = struct {
        /// Where it is, as `fetch.resolve` reads it; in `memory`.
        address: []u8,
        /// Null for a file that could not be had or read.
        doc: ?*Doc,
    };

    pub fn deinit(d: *Documents) void {
        const memory = d.memory orelse return;
        for (d.entries.items()) |e| {
            if (e.doc) |doc| doc.destroy();
            memory.free(u8, e.address);
        }
        d.entries.deinit(memory);
    }

    /// The element `url` names - `file#id`, its file not the page's -,
    /// null where it names one of the page's own (`#id`), none, a file
    /// that cannot be had, or one of another origin.
    pub fn elementOf(d: *Documents, url: []const u8) ?*const Node {
        return d.elementAt(url, d.base);
    }

    /// As `elementOf`, its file read against `base` - a style sheet's
    /// address, which its `url()`s are read against -, the page's
    /// `<base>` where null.
    pub fn elementAt(d: *Documents, url: []const u8, base: ?[]const u8) ?*const Node {
        const hash = mem.lastIndexOfScalar(u8, url, '#') orelse return null;
        if (hash == 0) return null;
        const id = url[hash + 1 ..];
        if (id.len == 0) return null;
        const doc = d.documentAt(url[0..hash], base orelse d.base) orelse return null;
        return tree.findId(doc.public.node, id);
    }

    /// The document of the file `address` names, fetched the first
    /// time; null for none.
    pub fn documentOf(d: *Documents, address: []const u8) ?*Doc {
        return d.documentAt(address, d.base);
    }

    fn documentAt(d: *Documents, address: []const u8, base: ?[]const u8) ?*Doc {
        const memory = d.memory orelse return null;
        const f = d.fetch orelse return null;
        var room: [page_mod.most_address + 1]u8 = undefined;
        const resolved = f.resolve(f.context, address, base, &room) orelse return null;
        for (d.entries.items()) |e| {
            if (mem.eql(u8, e.address, resolved)) return e.doc;
        }
        if (d.entries.len >= most_files) return null;
        const kept = memory.alloc(u8, resolved.len) orelse return null;
        @memcpy(kept, resolved);
        // Of another origin than the page's: not loaded, as Chrome. The
        // page's own address in the same room: one on the stack.
        if (f.resolve(f.context, "", base, &room)) |own| {
            // An address of its own origin as written, too: a fetch may
            // read one as a path of its own (htmlcompare's).
            if (!sameOrigin(own, kept) or (originOf(address).len > 0 and !sameOrigin(own, address))) {
                memory.free(u8, kept);
                return null;
            }
        }
        const doc = read(memory, f, address, base);
        d.entries.append(memory, .{ .address = kept, .doc = doc }) catch {
            if (doc) |one| one.destroy();
            memory.free(u8, kept);
            return null;
        };
        return doc;
    }
};

fn read(memory: Memory, f: page_mod.Fetch, address: []const u8, base: ?[]const u8) ?*Doc {
    const bytes = f.fetch(f.context, address, base) orelse return null;
    defer f.release(f.context, bytes);
    // A `data:` address's bytes are the file's, as any other's.
    const parsed = parse_mod.parse(memory, bytes, .{ .xml = true }) catch return null;
    return parsed.doc;
}

/// The scheme and host of an address - up to the path after `://` -,
/// empty for a file's path.
fn originOf(address: []const u8) []const u8 {
    if (mem.startsWith(u8, address, "data:")) return "";
    const at = mem.indexOf(u8, address, "://") orelse return "";
    const path = mem.indexOfScalarPos(u8, address, at + 3, '/') orelse address.len;
    return address[0..path];
}

/// Whether two addresses are of one origin: a `data:` address is of
/// the page's, as Chrome loads one.
pub fn sameOrigin(a: []const u8, b: []const u8) bool {
    if (mem.startsWith(u8, b, "data:")) return true;
    return std.ascii.eqlIgnoreCase(originOf(a), originOf(b));
}

test "origins: a host's, a path's none, a data address the page's" {
    try std.testing.expect(sameOrigin("http://a.b:8/x/y.html", "http://a.b:8/z.svg"));
    try std.testing.expect(!sameOrigin("http://a.b:8/x/y.html", "http://localhost:8/z.svg"));
    try std.testing.expect(sameOrigin("/tmp/x.html", "/tmp/y.svg"));
    try std.testing.expect(sameOrigin("http://a.b/x.html", "data:image/svg+xml,<svg/>"));
}
