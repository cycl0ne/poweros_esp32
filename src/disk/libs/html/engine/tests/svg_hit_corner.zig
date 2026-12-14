// SPDX-License-Identifier: MIT
//! A point on a corner of a graphic of an inline `<svg>` exactly finds
//! it, as Chrome 159 finds it (html.library 1.64, `inline_svg.hitAt`):
//! the pictures of the hit file cover a pixel there only a quarter, its
//! edges a half, so the graphic is found by the pixels round the point.
//! The pictures here are drawn as vector.library draws one with its
//! edges sharp: a pixel painted where the shape covers more than half
//! of it.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const sdk = @import("sdk");
const sdk_html = sdk.html;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const data = @import("../data.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const inline_svg = @import("../page/inline_svg.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Node = tree.Node;

/// The rectangle the page's one graphic is, in pixels.
const shape = [4]f32{ 100, 20, 200, 80 };

/// The pictures of a page: a hit file (it holds `inline_svg.hit_sheet`)
/// draws `shape` in the colour numbered 1, moved as the file's last
/// `translate` says; any other file is clear.
const Pictures = struct {
    open_count: usize = 0,

    const File = struct { bytes: []u8, file: []u8, shift: [2]f32 = .{ 0, 0 } };

    fn pictures(p: *Pictures) seam.Pictures {
        return .{ .context = p, .vtable = &.{ .open = open, .close = close, .openIn = openIn, .pixelAt = pixelAt } };
    }

    fn open(context: *anyopaque, address: []const u8, _: ?[]const u8, size: *seam.Pictures.Size) ?*anyopaque {
        const p: *Pictures = @ptrCast(@alignCast(context));
        const room = data.room(address) orelse return null;
        const f = testing.allocator.create(File) catch return null;
        f.* = .{ .bytes = testing.allocator.alloc(u8, room) catch {
            testing.allocator.destroy(f);
            return null;
        }, .file = undefined };
        f.file = data.decode(address, f.bytes) orelse {
            testing.allocator.free(f.bytes);
            testing.allocator.destroy(f);
            return null;
        };
        f.shift = shiftOf(f.file);
        p.open_count += 1;
        size.* = .{ .width = 300 * unit, .height = 100 * unit, .drawn = true };
        return f;
    }

    fn openIn(context: *anyopaque, handle: *anyopaque, _: i32, _: i32) ?*anyopaque {
        const p: *Pictures = @ptrCast(@alignCast(context));
        const from: *File = @ptrCast(@alignCast(handle));
        const f = testing.allocator.create(File) catch return null;
        f.* = .{ .bytes = testing.allocator.dupe(u8, from.file) catch {
            testing.allocator.destroy(f);
            return null;
        }, .file = undefined, .shift = from.shift };
        f.file = f.bytes;
        p.open_count += 1;
        return f;
    }

    fn close(context: *anyopaque, handle: *anyopaque) void {
        const p: *Pictures = @ptrCast(@alignCast(context));
        const f: *File = @ptrCast(@alignCast(handle));
        testing.allocator.free(f.bytes);
        testing.allocator.destroy(f);
        p.open_count -= 1;
    }

    /// The move of the file's last `translate(x,y)`.
    fn shiftOf(file: []const u8) [2]f32 {
        const at = mem.lastIndexOf(u8, file, "translate(") orelse return .{ 0, 0 };
        const end = mem.indexOfScalarPos(u8, file, at, ')') orelse return .{ 0, 0 };
        const inside = file[at + "translate(".len .. end];
        const comma = mem.indexOfScalar(u8, inside, ',') orelse return .{ 0, 0 };
        return .{
            std.fmt.parseFloat(f32, inside[0..comma]) catch 0,
            std.fmt.parseFloat(f32, inside[comma + 1 ..]) catch 0,
        };
    }

    fn pixelAt(_: *anyopaque, handle: *anyopaque, width: i32, height: i32, x: i32, y: i32) u32 {
        const f: *File = @ptrCast(@alignCast(handle));
        if (mem.indexOf(u8, f.file, inline_svg.hit_sheet) == null) return 0;
        if (x < 0 or y < 0 or x >= width or y >= height) return 0;
        // The pixel's square, in the shape's units.
        const left = @as(f32, @floatFromInt(@divFloor(x, unit))) - f.shift[0];
        const top = @as(f32, @floatFromInt(@divFloor(y, unit))) - f.shift[1];
        const across = @max(@min(left + 1, shape[2]) - @max(left, shape[0]), 0);
        const down = @max(@min(top + 1, shape[3]) - @max(top, shape[1]), 0);
        if (across * down <= 0.5) return 0;
        var room: [7]u8 = undefined;
        const text = inline_svg.hitColour(1, &room);
        return 0xFF000000 | (std.fmt.parseInt(u32, text[1..], 16) catch unreachable);
    }
};

const Laid = struct {
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},
    pictures: Pictures = .{},
    doc: *tree.Doc = undefined,
    page: *page_mod.Page = undefined,

    fn init(l: *Laid, html: []const u8) !void {
        l.* = .{};
        l.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer l.doc.destroy();
        l.page = try page_mod.Page.create(memory_mod.test_memory, &l.doc.public, .{
            .styler = l.styler.styler(),
            .fonts = l.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .pictures = l.pictures.pictures(),
        });
        errdefer l.page.destroy();
        try l.page.layOut(800, 600);
    }

    fn deinit(l: *Laid) void {
        l.page.destroy();
        l.doc.destroy();
        testing.expectEqual(@as(usize, 0), l.pictures.open_count) catch @panic("a picture left open");
    }

    fn node(l: *const Laid, id: []const u8) *const Node {
        return tree.findId(l.doc.public.node, id).?;
    }

    /// What is at (`x`, `y`) of the page, in pixels.
    fn at(l: *Laid, x: i32, y: i32) ?*const Node {
        const got = l.page.hit(x * unit, y * unit) orelse return null;
        return got.node;
    }
};

test "a point on a corner of an inline svg's rect exactly finds the rect, as Chrome 159 finds it; a point a pixel off a corner or an edge the svg" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } svg { display: block }</style>
        \\<svg id="s" width="300" height="100"><rect id="r" x="100" y="20" width="100" height="60"/></svg>
    );
    defer laid.deinit();
    const r = laid.node("r");
    const s = laid.node("s");
    // Inside, on an edge, and on each corner.
    for ([_][2]i32{ .{ 150, 50 }, .{ 100, 50 }, .{ 200, 50 }, .{ 150, 20 }, .{ 150, 80 }, .{ 100, 20 }, .{ 200, 20 }, .{ 100, 80 }, .{ 200, 80 } }) |p| {
        try testing.expectEqual(r, laid.at(p[0], p[1]).?);
    }
    // A pixel off.
    for ([_][2]i32{ .{ 99, 50 }, .{ 201, 50 }, .{ 150, 19 }, .{ 150, 81 }, .{ 99, 19 }, .{ 99, 20 }, .{ 100, 19 }, .{ 201, 81 }, .{ 200, 81 }, .{ 201, 80 } }) |p| {
        try testing.expectEqual(s, laid.at(p[0], p[1]).?);
    }
}
