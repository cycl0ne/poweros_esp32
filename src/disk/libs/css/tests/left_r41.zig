// SPDX-License-Identifier: MIT
//! css.library 1.49's sheet addresses of `filter: url()` and
//! `clip-path: url()` (`Filter.base`, `Box.clip_path_base`), read
//! through the jump table.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const utility = sdk.utility;
const host = @import("host_rom");
const kexec = host.exec;
const css_init = @import("../css_init.zig");

const testing = std.testing;
const CSSBase = sdk.interface.css.CSSBase;

/// Memory lent to exec, for the sheets, the cascade and its styles.
var lent: [1024 * 1024]u8 align(16) = undefined;

test "filter: and clip-path: url() keep the address of the sheet they were written in (1.49)" {
    try kexec.setUp();
    const sys = kexec.SysBase.iface();
    const region = sys.AddMemList(lent.len, sdk.exec.MEMF_ANY, 0, &lent, "lent").?;
    _ = try host.unicode.makeForTests();
    const utility_made = kexec.InitResident(kexec.SysBase, &host.utility.utility_library_tag, null) orelse return error.NoUtility;
    const made = kexec.InitResident(kexec.SysBase, &css_init.css_library_tag, null) orelse return error.NoLibrary;
    const cb: *CSSBase = @ptrCast(sys.OpenLibrary(css.CSSNAME, css.CSS_VERSION) orelse return error.NoBase);

    const text =
        \\p { filter: url(f.svg#f) blur(1px); clip-path: url(c.svg#c) }
        \\span { clip-path: inset(1px) }
    ;
    const address = "styles/site.css";
    const tags = [_]utility.TagItem{ .{ .tag = css.CSSA_Address, .data = @intFromPtr(address) }, .{} };
    const sheet = cb.ParseSheetTagList(text, text.len, &tags).?;
    const own_text = "div { filter: url(g.svg#g); clip-path: url(d.svg#d) }";
    const own = cb.ParseSheetTagList(own_text, own_text.len, null).?;
    const cascade = cb.CreateCascadeTagList(null).?;
    try testing.expect(cb.AddSheet(cascade, sheet));
    try testing.expect(cb.AddSheet(cascade, own));

    const p = css.Element{ .name = "p" };
    const p_style = cb.StyleElement(cascade, &p).?;
    try testing.expectEqual(@as(u32, 2), p_style.box.filter_count);
    const filters = p_style.box.filters.?;
    try testing.expectEqualStrings("f.svg#f", std.mem.span(filters[0].url.?));
    try testing.expectEqualStrings(address, std.mem.span(filters[0].base.?));
    try testing.expectEqualStrings("c.svg#c", std.mem.span(p_style.box.clip_path.?));
    try testing.expectEqualStrings(address, std.mem.span(p_style.box.clip_path_base.?));
    try testing.expectEqualStrings("c.svg#c", std.mem.span(p_style.effects.clip_path.url.?));
    cb.LeaveElement(cascade);

    // A sheet given no address: the document's.
    const div = css.Element{ .name = "div" };
    const div_style = cb.StyleElement(cascade, &div).?;
    try testing.expect(div_style.box.filters.?[0].base == null);
    try testing.expect(div_style.box.clip_path_base == null);
    cb.LeaveElement(cascade);

    // A shape: no address, and none to read it against.
    const span = css.Element{ .name = "span" };
    const span_style = cb.StyleElement(cascade, &span).?;
    try testing.expect(span_style.box.clip_path == null);
    try testing.expect(span_style.box.clip_path_base == null);
    cb.LeaveElement(cascade);

    cb.DisposeCascade(cascade);
    cb.DisposeSheet(own);
    cb.DisposeSheet(sheet);

    sys.CloseLibrary(cb.lib());
    _ = sys.RemLibrary(@ptrCast(@alignCast(made)));
    const utility_library: *sdk.exec.Library = @ptrCast(@alignCast(utility_made));
    try testing.expectEqual(@as(u16, 0), utility_library.open_cnt);
    host.utility.freeForTests(@ptrCast(@alignCast(utility_library)));
    try kexec.expectNoLeaks();
    try testing.expectEqual(@intFromPtr(region.upper) - @intFromPtr(region.lower), region.free);
    sys.Remove(&region.node);
    kexec.deinit();
}
