// SPDX-License-Identifier: MIT
//! A header cell's `text-align: -internal-center` (html.library 1.61,
//! css.library 1.32): the system's sheet's, as Chrome 158's, not a
//! hint of the page's - centred where what it is in leaves its
//! alignment at `start`, else aligned as that is; a `revert` back to
//! it; the keyword read in no page's sheet nor `style` attribute.
//! Against getComputedStyle in Chrome, and the line's place in the
//! fixed test font (`seam.Fixed`: a character half an em across).

const std = @import("std");
const css = @import("sdk").css;
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Node = tree.Node;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{},

    fn init(laid: *Laid, html: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    fn node(laid: *Laid, id: []const u8) !*const Node {
        return tree.findId(laid.doc.public.node, id) orelse error.NoSuchElement;
    }

    fn aligned(laid: *Laid, id: []const u8) !css.TextAlign {
        const record = laid.page.records.get(try laid.node(id)) orelse return error.NoStyle;
        return record.style.text.text_align;
    }
};

test "a th's text-align as Chrome 158 computes it: center under start, else what it is in says; what is in it inherits that; revert, all: revert and revert-layer back to the system's rule; -internal-center read in no page's sheet nor style attribute" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>
        \\.l { text-align: left } .r { text-align: right } .e { text-align: end } .j { text-align: justify } .s { text-align: start }
        \\#rv, #rvd { text-align: revert } #all { all: revert } #own { text-align: -internal-center }
        \\#rl { text-align: revert-layer }
        \\#inh { text-align: inherit } #ini { text-align: initial }
        \\</style>
        \\<table><tr><th id=plain>x<div id=plain_in>y</div></th></tr></table>
        \\<div class=s><table><tr><th id=start>x</th></tr></table></div>
        \\<div class=l><table><tr><th id=left>x<div id=left_in>y</div></th></tr></table></div>
        \\<div class=r><table><tr><th id=right>x</th><th id=rv>x</th><th id=all>x</th><th id=rl>x</th></tr></table></div>
        \\<div class=e><table><tr><th id=end>x</th></tr></table></div>
        \\<table><tr class=j><th id=justify>x</th></tr></table>
        \\<center><table><tr><th id=centre>x</th></tr></table></center>
        \\<div style="text-align: -webkit-right"><table><tr><th id=wright>x</th></tr></table></div>
        \\<table><tr><th id=rvd>x</th><th id=inh>x</th><th id=ini>x</th></tr></table>
        \\<div class=l><table><tr><th id=own>x</th><th id=attr style="text-align: -internal-center">x</th></tr></table></div>
        \\<table><tr><th id=nested><table><tr><th id=inner>x</th><td id=td>x</td></tr></table></th></tr></table>
        \\<table><tr><th id=block style="display: block">x</th></tr></table>
        \\<table><tr><th id=aligned align=left>x</th></tr></table>
        \\<p id=p style="text-align: -internal-center">x</p>
    );
    defer laid.deinit();
    const Case = struct { id: []const u8, aligned: css.TextAlign };
    const cases = [_]Case{
        .{ .id = "plain", .aligned = .center },
        .{ .id = "plain_in", .aligned = .center },
        .{ .id = "start", .aligned = .center },
        .{ .id = "left", .aligned = .left },
        .{ .id = "left_in", .aligned = .left },
        .{ .id = "right", .aligned = .right },
        .{ .id = "rv", .aligned = .right },
        .{ .id = "all", .aligned = .right },
        .{ .id = "rl", .aligned = .right },
        .{ .id = "end", .aligned = .end },
        .{ .id = "justify", .aligned = .justify },
        // An HTML table's -webkit- value set back to start.
        .{ .id = "centre", .aligned = .center },
        .{ .id = "wright", .aligned = .center },
        .{ .id = "rvd", .aligned = .center },
        .{ .id = "inh", .aligned = .start },
        .{ .id = "ini", .aligned = .start },
        .{ .id = "own", .aligned = .left },
        .{ .id = "attr", .aligned = .left },
        .{ .id = "nested", .aligned = .center },
        .{ .id = "inner", .aligned = .center },
        .{ .id = "td", .aligned = .center },
        .{ .id = "block", .aligned = .center },
        .{ .id = "aligned", .aligned = .webkit_left },
        .{ .id = "p", .aligned = .start },
    };
    for (cases) |case| {
        const got = try laid.aligned(case.id);
        if (got != case.aligned) {
            std.debug.print("#{s}: {s}, Chrome {s}\n", .{ case.id, @tagName(got), @tagName(case.aligned) });
            return error.TestExpectedEqual;
        }
    }
}
