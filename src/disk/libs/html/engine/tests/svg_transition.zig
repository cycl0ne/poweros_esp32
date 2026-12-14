// SPDX-License-Identifier: MIT
//! The CSS transitions of the elements of an inline `<svg>` run, as
//! Chrome 159 runs them (html.library 1.64, `animate.Motions.
//! styledInSvg`): a state that changes an element's style starts them
//! from the style it had, each frame writing its svg's file again, the
//! last at the style the state gave.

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
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;
const Node = tree.Node;

/// The pictures of a page: each `data:` address's file decoded, the
/// last one opened kept to be read.
const Pictures = struct {
    open_count: usize = 0,
    last: [4096]u8 = undefined,
    last_len: usize = 0,

    const File = struct { bytes: []u8 };

    fn pictures(p: *Pictures) seam.Pictures {
        return .{ .context = p, .vtable = &.{ .open = open, .close = close } };
    }

    fn open(context: *anyopaque, address: []const u8, _: ?[]const u8, size: *seam.Pictures.Size) ?*anyopaque {
        const p: *Pictures = @ptrCast(@alignCast(context));
        const room = data.room(address) orelse return null;
        const f = testing.allocator.create(File) catch return null;
        f.bytes = testing.allocator.alloc(u8, room) catch {
            testing.allocator.destroy(f);
            return null;
        };
        const file = data.decode(address, f.bytes) orelse {
            testing.allocator.free(f.bytes);
            testing.allocator.destroy(f);
            return null;
        };
        p.last_len = @min(file.len, p.last.len);
        @memcpy(p.last[0..p.last_len], file[0..p.last_len]);
        p.open_count += 1;
        size.* = .{ .width = 300 * unit, .height = 100 * unit, .drawn = true };
        return f;
    }

    fn close(context: *anyopaque, handle: *anyopaque) void {
        const p: *Pictures = @ptrCast(@alignCast(context));
        const f: *File = @ptrCast(@alignCast(handle));
        testing.allocator.free(f.bytes);
        testing.allocator.destroy(f);
        p.open_count -= 1;
    }

    /// The last file opened has `text`.
    fn has(p: *const Pictures, text: []const u8) bool {
        return mem.indexOf(u8, p.last[0..p.last_len], text) != null;
    }
};

const Clock = struct {
    t: f64 = 0,
    fn now(context: ?*anyopaque) f64 {
        const c: *Clock = @ptrCast(@alignCast(context.?));
        return c.t;
    }
};

test "an element of an inline svg hovered: its fill's transition runs from its colour before, a frame its svg's file written again, ending at the colour hovered" {
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    var pictures: Pictures = .{};
    const doc = (try parse.parse(memory_mod.test_memory,
        \\<!DOCTYPE html><style>body { margin: 0 } svg { display: block }
        \\#c { fill: rgb(255, 0, 0); transition: fill 1s linear } #c:hover { fill: rgb(0, 0, 255) }</style>
        \\<svg id="s" width="300" height="100"><circle id="c" cx="50" cy="50" r="40"/></svg>
    , .{})).doc;
    defer doc.destroy();
    var clock = Clock{};
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
        .pictures = pictures.pictures(),
        .seconds = .{ .context = &clock, .now = Clock.now },
    });
    defer {
        page.destroy();
        testing.expectEqual(@as(usize, 0), pictures.open_count) catch @panic("a picture left open");
    }
    try page.layOut(800, 600);
    try testing.expect(pictures.has("#ff0000"));
    // Nothing runs before.
    try testing.expectEqual(@as(u64, 0), try page.animate());
    const circle = tree.findId(doc.public.node, "c").?;
    _ = try page.setState(circle, sdk_html.HTMLSTATE_HOVER, sdk_html.HTMLSTATE_HOVER);
    // Halfway: between red and blue, a frame due.
    clock.t = 0.5;
    try testing.expect(try page.animate() > 0);
    try testing.expect(!pictures.has("#ff0000") and !pictures.has("#0000ff"));
    try testing.expect(pictures.has("#80007f") or pictures.has("#7f0080") or pictures.has("#800080") or pictures.has("#7f007f"));
    // Ended: blue, nothing due once the frame after its end is drawn.
    clock.t = 1.5;
    var frames: usize = 0;
    while (try page.animate() > 0) : (frames += 1) {
        clock.t += 1.0 / 60.0;
        try testing.expect(frames < 3);
    }
    try testing.expect(pictures.has("#0000ff"));
}
