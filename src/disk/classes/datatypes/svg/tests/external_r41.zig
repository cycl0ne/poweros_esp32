// SPDX-License-Identifier: MIT
//! svg.datatype 1.28: the elements of other files a document names,
//! copied in before it is read (`external.expand`), as Chrome 159 loads
//! them for a file shown by itself, an `<iframe>`'s or an `<object>`'s.

const std = @import("std");
const testing = std.testing;
const external = @import("../external.zig");

/// The files and memory of a test.
const Host = struct {
    const File = struct { address: []const u8, bytes: []const u8 };
    files: []const File,
    fetched: u32 = 0,
    released: u32 = 0,
    room: [64 * 1024]u8 align(16) = undefined,
    used: usize = 0,

    fn resolve(context: *anyopaque, address: []const u8, from: []const u8, into: *[external.most_address + 1]u8) ?usize {
        _ = context;
        // Beside `from`: its folder, then the name.
        const folder = if (std.mem.indexOf(u8, address, "://") != null) 0 else if (std.mem.lastIndexOfScalar(u8, from, '/')) |s| s + 1 else 0;
        const whole = from[0..folder].len + address.len;
        if (whole > external.most_address) return null;
        @memcpy(into[0..folder], from[0..folder]);
        @memcpy(into[folder..whole], address);
        into[whole] = 0;
        return whole;
    }

    fn fetch(context: *anyopaque, address: [*:0]const u8) ?[]const u8 {
        const h: *Host = @ptrCast(@alignCast(context));
        const name = std.mem.span(address);
        for (h.files) |f| if (std.mem.eql(u8, f.address, name)) {
            h.fetched += 1;
            return f.bytes;
        };
        return null;
    }

    fn release(context: *anyopaque, bytes: []const u8) void {
        _ = bytes;
        const h: *Host = @ptrCast(@alignCast(context));
        h.released += 1;
    }

    fn alloc(context: *anyopaque, size: usize) ?[*]u8 {
        const h: *Host = @ptrCast(@alignCast(context));
        if (h.used + size > h.room.len) return null;
        const at = h.room[h.used..].ptr;
        h.used += std.mem.alignForward(usize, size, 16);
        return at;
    }

    fn free(context: *anyopaque, memory: [*]u8) void {
        _ = context;
        _ = memory;
    }

    fn expand(h: *Host, source: []const u8, text: []const u8) ?[]u8 {
        const e = std.testing.allocator.create(external.Expander) catch return null;
        defer std.testing.allocator.destroy(e);
        e.* = .{ .host = .{ .context = h, .resolve = resolve, .fetch = fetch, .release = release, .alloc = alloc, .free = free }, .source = source };
        return external.expand(e, text);
    }
};

test "expand: another file's gradient named by fill, copied in as __ext0 and the address written as #__ext0; the file read once and given back" {
    var h = Host{ .files = &.{
        .{ .address = "http://a.test/d/paints.svg", .bytes = "<svg xmlns='http://www.w3.org/2000/svg'><linearGradient id='g'><stop offset='0' stop-color='lime'/></linearGradient><rect id='other'/></svg>" },
    } };
    const out = h.expand("http://a.test/d/page.svg", "<svg xmlns='http://www.w3.org/2000/svg'><rect fill='url(paints.svg#g)' width='10' height='10'/><rect style='stroke: url(paints.svg#g)'/></svg>").?;
    try testing.expect(std.mem.indexOf(u8, out, "url(#__ext0)") != null);
    try testing.expect(std.mem.indexOf(u8, out, "paints.svg") == null);
    // One copy, at the end of the root, its own id left out.
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, out, "<linearGradient"));
    try testing.expect(std.mem.indexOf(u8, out, "id='g'") == null and std.mem.indexOf(u8, out, "id=\"g\"") == null);
    try testing.expect(std.mem.endsWith(u8, out, "</defs></svg>"));
    try testing.expect(std.mem.indexOf(u8, out, "other") == null);
    try testing.expectEqual(@as(u32, 1), h.fetched);
    try testing.expectEqual(h.fetched, h.released);
}

test "expand: a mask of another file is the empty mask, as Chrome 159 draws one; another origin and a file that is none are left as written" {
    var h = Host{ .files = &.{
        .{ .address = "http://a.test/m.svg", .bytes = "<svg xmlns='http://www.w3.org/2000/svg'><mask id='m'><rect width='9' height='9' fill='white'/></mask></svg>" },
        .{ .address = "http://b.test/c.svg", .bytes = "<svg xmlns='http://www.w3.org/2000/svg'><clipPath id='c'><rect width='9' height='9'/></clipPath></svg>" },
    } };
    const out = h.expand("http://a.test/page.svg", "<svg xmlns='http://www.w3.org/2000/svg'><rect mask='url(m.svg#m)' width='10' height='10'/></svg>").?;
    try testing.expect(std.mem.indexOf(u8, out, "url(#" ++ external.nothing_mask ++ ")") != null);
    try testing.expect(std.mem.indexOf(u8, out, "<mask id=\"" ++ external.nothing_mask ++ "\"/>") != null);
    // Of another origin: not fetched, nothing to write.
    try testing.expect(h.expand("http://a.test/page.svg", "<svg xmlns='http://www.w3.org/2000/svg'><rect clip-path='url(http://b.test/c.svg#c)'/></svg>") == null);
    try testing.expect(h.expand("http://a.test/page.svg", "<svg xmlns='http://www.w3.org/2000/svg'><rect clip-path='url(none.svg#c)'/></svg>") == null);
    try testing.expect(external.sameOrigin("http://a.test/x.svg", "data:image/svg+xml,<svg/>"));
    try testing.expect(!external.sameOrigin("http://a.test/x.svg", "https://a.test/x.svg"));
}

test "elementById: the start tag's < to the end of its end tag, an empty element's own tag" {
    const text = "<svg><g id='a'><g><rect id='b'/></g></g><circle id='c'></circle></svg>";
    const a = external.elementById(text, "a").?;
    try testing.expectEqualStrings("<g id='a'><g><rect id='b'/></g></g>", text[a[0]..a[1]]);
    const b = external.elementById(text, "b").?;
    try testing.expectEqualStrings("<rect id='b'/>", text[b[0]..b[1]]);
    try testing.expect(external.elementById(text, "z") == null);
}
