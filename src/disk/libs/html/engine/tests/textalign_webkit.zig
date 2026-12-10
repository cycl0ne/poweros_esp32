// SPDX-License-Identifier: MIT
//! `text-align`'s `-webkit-left`, `-webkit-right` and `-webkit-center`
//! (css.library 1.26, html.library 1.53): HTML's `align` and `<center>`
//! as Chrome 158 maps them onto the three, and the blocks a box with one
//! of them moves - against the boxes Chrome gives the same markup, its
//! `getBoundingClientRect`s in pixels, across from the container's
//! left. The text is in the fixed test font (`seam.Fixed`: a character
//! half an em across), so a line's place is worked out from its width.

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
const unit = seam.unit;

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

    fn style(laid: *Laid, id: []const u8) !*const css.Style {
        const record = laid.page.records.get(try laid.node(id)) orelse return error.NoStyle;
        return record.style;
    }

    /// The border box of `id`, in 64ths, across from the left of the
    /// container `in` and down from its top.
    fn rect(laid: *Laid, in: []const u8, id: []const u8) ![4]i32 {
        const c = laid.page.nodeBox(try laid.node(in)) orelse return error.NoBox;
        const r = laid.page.nodeBox(try laid.node(id)) orelse return error.NoBox;
        return .{ r.x - c.x, r.y - c.y, r.width, r.height };
    }

    /// `id`'s left in `in` as Chrome has it, in pixels.
    fn expectX(laid: *Laid, in: []const u8, id: []const u8, x: f64) !void {
        const got = (try laid.rect(in, id))[0];
        const want: i32 = @intFromFloat(@round(x * unit));
        if (got != want) {
            std.debug.print("#{s} in #{s}: x {d:.3}, Chrome {d:.3}\n", .{ id, in, @as(f64, @floatFromInt(got)) / unit, x });
            return error.TestExpectedEqual;
        }
    }

    /// `id`'s left, top and width in `in` as Chrome has them, in pixels.
    fn expect(laid: *Laid, in: []const u8, id: []const u8, x: f64, y: f64, w: f64) !void {
        const got = try laid.rect(in, id);
        for ([3]f64{ x, y, w }, got[0..3], [3][]const u8{ "x", "y", "width" }) |v, g, name| {
            const want: i32 = @intFromFloat(@round(v * unit));
            if (g != want) {
                std.debug.print("#{s} in #{s}: {s} {d:.3}, Chrome {d:.3}\n", .{ id, in, name, @as(f64, @floatFromInt(g)) / unit, v });
                return error.TestExpectedEqual;
            }
        }
    }

    fn expectAlign(laid: *Laid, id: []const u8, want: css.TextAlign) !void {
        const got = (try laid.style(id)).text.text_align;
        if (got != want) {
            std.debug.print("#{s}: text-align {s}, Chrome {s}\n", .{ id, @tagName(got), @tagName(want) });
            return error.TestExpectedEqual;
        }
    }
};

test "HTML's align and <center> as Chrome 158 maps them onto text-align: a div's, a p's and a table part's -webkit-, any other element's plain, a caption's and a center's from the sheet, a th's centred, an HTML table's set back to start" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><body>
        \\<div id=d1 align=center></div><div id=d2 align=LEFT></div><p id=p1 align=right></p><p id=p2 align=middle></p>
        \\<div id=d3 align=justify></div><div id=d4 align=" center "></div><div id=d5 align=foo></div><div id=d6 align=end></div>
        \\<h1 id=h align=center></h1><section id=sec align=-webkit-right></section><legend id=lg align=middle></legend>
        \\<div style="text-align: right"><span id=s1 align=middle></span><span id=s2 align=initial></span><span id=s3 align=inherit></span><span id=s4 align="center !important"></span></div>
        \\<center id=c1></center><center id=c2 align=left></center><center id=c3 align=foo><div id=c3d></div></center>
        \\<button id=btn align=left>b</button><img id=im align=center>
        \\<table><caption id=cap align=left>c</caption><tr><td id=td1 align=center>x</td><td id=td2 align=absmiddle>x</td><td id=td3 align=foo>x</td>
        \\<th id=th1>x</th><th id=th2 align=left>x</th><th id=th3 align=foo>x</th></tr>
        \\<tr align=right><th id=th4>x</th><td id=td4>x</td></tr><tbody align=center><tr><td id=td5>x</td></tr></tbody></table>
        \\<center><table id=ct><tr><td id=ctd>x</td></tr></table></center>
        \\<table id=ts style="text-align: -webkit-center"><tr><th id=tsh>x</th></tr></table>
        \\<div style="display: table; text-align: -webkit-center"><div id=dt style="display: table-cell">x</div></div>
    );
    defer laid.deinit();
    try laid.expectAlign("d1", .webkit_center);
    try laid.expectAlign("d2", .webkit_left);
    try laid.expectAlign("p1", .webkit_right);
    try laid.expectAlign("p2", .webkit_center);
    try laid.expectAlign("d3", .justify);
    try laid.expectAlign("d4", .center);
    try laid.expectAlign("d5", .start);
    try laid.expectAlign("d6", .end);
    try laid.expectAlign("h", .center);
    try laid.expectAlign("sec", .webkit_right);
    try laid.expectAlign("lg", .center);
    try laid.expectAlign("s1", .center);
    try laid.expectAlign("s2", .start);
    try laid.expectAlign("s3", .right);
    try laid.expectAlign("s4", .right);
    try laid.expectAlign("c1", .webkit_center);
    try laid.expectAlign("c2", .left);
    try laid.expectAlign("c3", .webkit_center);
    try laid.expectAlign("c3d", .webkit_center);
    try laid.expectAlign("btn", .center);
    try laid.expectAlign("im", .start);
    try laid.expectAlign("cap", .webkit_center);
    try laid.expectAlign("td1", .webkit_center);
    try laid.expectAlign("td2", .center);
    try laid.expectAlign("td3", .start);
    try laid.expectAlign("th1", .center);
    try laid.expectAlign("th2", .webkit_left);
    try laid.expectAlign("th3", .center);
    try laid.expectAlign("th4", .webkit_right);
    try laid.expectAlign("td4", .webkit_right);
    try laid.expectAlign("td5", .webkit_center);
    try laid.expectAlign("ct", .start);
    try laid.expectAlign("ctd", .start);
    try laid.expectAlign("ts", .start);
    try laid.expectAlign("tsh", .center);
    try laid.expectAlign("dt", .webkit_center);
}

test "blocks moved by -webkit-left, -webkit-right and -webkit-center as Chrome 158 moves them: in-flow block-level children without auto margins, from what their margins leave, not floats, boxes out of the flow, a flex or grid container's items, nor by left, right and center" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .c { width: 400px } .b { width: 100px; height: 10px }</style>
        \\<div id=t1 class=c style="text-align: -webkit-center"><div id=b1 class=b></div></div>
        \\<div id=t2 class=c style="text-align: -webkit-right"><div id=b2 class=b></div></div>
        \\<div id=t3 class=c style="text-align: -webkit-left; direction: rtl"><div id=b3 class=b></div></div>
        \\<div id=t4 class=c style="text-align: -webkit-center; direction: rtl"><div id=b4 class=b></div></div>
        \\<div id=t5 class=c style="text-align: -webkit-right; direction: rtl"><div id=b5 class=b></div></div>
        \\<div id=t6 class=c style="text-align: center"><div id=b6 class=b></div></div>
        \\<div id=t7 class=c style="text-align: right"><div id=b7 class=b></div></div>
        \\<div id=t8 class=c style="text-align: left; direction: rtl"><div id=b8 class=b></div></div>
        \\<div id=t9 class=c style="text-align: -webkit-center"><div id=b9 class=b style="margin-left: auto"></div></div>
        \\<div id=t10 class=c style="text-align: -webkit-center"><div id=b10 class=b style="margin-right: auto"></div></div>
        \\<div id=t11 class=c style="text-align: -webkit-center"><div id=b11 class=b style="margin-left: 20px"></div></div>
        \\<div id=t12 class=c style="text-align: -webkit-center"><div id=b12 class=b style="margin-left: 20px; margin-right: 60px"></div></div>
        \\<div id=t13 class=c style="text-align: -webkit-center"><div id=b13 class=b style="width: 500px"></div></div>
        \\<div id=t14 class=c style="text-align: -webkit-center; direction: rtl"><div id=b14 class=b style="width: 500px"></div></div>
        \\<div id=t15 class=c style="text-align: -webkit-center"><table id=b15 style="border-spacing: 0"><tr><td style="padding: 0"><div class=b></div></td></tr></table></div>
        \\<div id=t16 class=c style="text-align: -webkit-center"><div id=b16 class=b style="float: left"></div><div id=c16 class=b style="float: right"></div></div>
        \\<div id=t17 class=c style="text-align: -webkit-center; position: relative; height: 12px"><div id=b17 class=b style="position: absolute"></div></div>
        \\<div id=t18 class=c style="text-align: -webkit-center"><div id=b18 class=b style="display: flex"></div></div>
        \\<div id=t19 class=c style="text-align: -webkit-center"><div><div id=b19 class=b></div></div></div>
        \\<div id=t20 class=c style="text-align: -webkit-center"><div style="text-align: center"><div id=b20 class=b></div></div></div>
        \\<div id=t21 class=c style="text-align: -webkit-center; display: flex"><div id=b21 class=b></div></div>
        \\<div id=t22 class=c style="text-align: -webkit-center; display: grid"><div id=b22 class=b></div></div>
        \\<div id=t24 class=c style="text-align: -webkit-center"><ul style="margin: 0; padding: 0"><li id=b24 class=b style="list-style: none"></li></ul></div>
        \\<div id=t28 class=c style="text-align: -webkit-center"><div id=b28 class=b style="max-width: 80px; width: auto"></div><div id=c28 class=b style="min-width: 450px; width: auto"></div></div>
        \\<div id=t36 class=c style="text-align: -webkit-center; padding-left: 40px; width: 360px"><div id=b36 class=b style="box-sizing: border-box; padding: 0 10px; border: 5px solid"></div></div>
        \\<div id=t37 class=c style="text-align: -webkit-center"><div id=b37 style="display: table; width: 100px; height: 10px"></div></div>
        \\<div id=t40 class=c style="text-align: -webkit-center"><div id=b40 class=b style="min-width: 200px"></div></div>
        \\<div id=t42 class=c style="text-align: -webkit-center; direction: rtl"><div id=b42 class=b style="width: 100.015625px"></div></div>
        \\<div id=t43 class=c style="text-align: -webkit-center"><div id=b43 class=b style="width: 100.015625px"></div></div>
    );
    defer laid.deinit();
    const Case = struct { []const u8, []const u8, f64 };
    const cases = [_]Case{
        .{ "t1", "b1", 150 },          .{ "t2", "b2", 300 },    .{ "t3", "b3", 0 },
        .{ "t4", "b4", 150 },          .{ "t5", "b5", 300 },    .{ "t6", "b6", 0 },
        .{ "t7", "b7", 0 },            .{ "t8", "b8", 300 },    .{ "t9", "b9", 300 },
        .{ "t10", "b10", 0 },          .{ "t11", "b11", 160 },  .{ "t12", "b12", 130 },
        .{ "t13", "b13", 0 },          .{ "t14", "b14", -100 }, .{ "t15", "b15", 150 },
        .{ "t16", "b16", 0 },          .{ "t16", "c16", 300 },  .{ "t17", "b17", 0 },
        .{ "t18", "b18", 150 },        .{ "t19", "b19", 150 },  .{ "t20", "b20", 0 },
        .{ "t21", "b21", 0 },          .{ "t22", "b22", 0 },    .{ "t24", "b24", 150 },
        .{ "t28", "b28", 160 },        .{ "t28", "c28", 0 },    .{ "t36", "b36", 170 },
        .{ "t37", "b37", 150 },        .{ "t40", "b40", 100 },
        // To a 64th: Blink's half of what is left, from the start side.
         .{ "t42", "b42", 150 },
        .{ "t43", "b43", 149.984375 },
    };
    for (cases) |c| try laid.expectX(c[0], c[1], c[2]);
}

test "beside floats a box that avoids them put in the room they leave as Chrome 158 puts it: from the room's start or its own margin, along by its auto margins or the -webkit- side within the room" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .c { width: 400px; display: flow-root; margin-bottom: 40px }
        \\.f { float: left; height: 30px; width: 150px } .fr { float: right; height: 30px; width: 150px }
        \\.x { display: flow-root; width: 100px; height: 10px }</style>
        \\<div id=ca class=c style="text-align: -webkit-center"><div class=f></div><div id=a class=x style="margin-left: 20px"></div></div>
        \\<div id=cb class=c style="text-align: -webkit-center"><div class=f></div><div id=b class=x style="margin-left: 200px"></div></div>
        \\<div id=cc class=c style="text-align: -webkit-center"><div class=f></div><div id=c class=x style="margin: 0 auto"></div></div>
        \\<div id=cd class=c style="text-align: -webkit-center"><div class=f></div><div id=d class=x style="margin-left: auto"></div></div>
        \\<div id=ce class=c style="text-align: -webkit-center"><div class=f></div><div id=e class=x style="margin-left: 20px; margin-right: auto"></div></div>
        \\<div id=cf class=c><div class=f></div><div id=f class=x style="margin-left: 20px"></div></div>
        \\<div id=cg class=c style="text-align: -webkit-center; direction: rtl"><div class=fr></div><div id=g class=x></div></div>
        \\<div id=ch class=c style="text-align: -webkit-right"><div class=fr></div><div id=h class=x></div></div>
        \\<div id=ci class=c style="text-align: -webkit-center"><div class=f></div><div id=i class=x style="margin-right: 60px"></div></div>
        \\<div id=cj class=c style="text-align: -webkit-center"><div class=f></div><div id=j class=x style="margin-left: -60px"></div></div>
        \\<div id=cl class=c style="text-align: -webkit-center"><div class=f style="width: 50px"></div><div id=l class=x style="margin-left: 120px"></div></div>
        \\<div id=cm class=c style="text-align: -webkit-center"><div class=f></div><div id=m class=x style="width: auto; max-width: 100px"></div></div>
        \\<div id=cn class=c style="text-align: -webkit-left; direction: rtl"><div class=fr></div><div id=n class=x style="margin-right: 20px"></div></div>
        \\<div id=co class=c><div class=f></div><div id=o class=x style="margin-left: 200px"></div></div>
        \\<div id=cp class=c style="text-align: -webkit-right"><div class=f></div><div id=p class=x style="margin-right: 30px"></div></div>
        \\<div id=cq class=c style="text-align: -webkit-center"><div class=f></div><table id=q style="border-spacing: 0; width: 100px; height: 10px"></table></div>
        \\<div id=cr class=c><div class=f></div><table id=r style="border-spacing: 0; width: 100px; height: 10px; margin: 0 auto"></table></div>
    );
    defer laid.deinit();
    const Case = struct { []const u8, []const u8, f64 };
    const cases = [_]Case{
        .{ "ca", "a", 215 }, .{ "cb", "b", 200 }, .{ "cc", "c", 225 }, .{ "cd", "d", 300 },
        .{ "ce", "e", 150 }, .{ "cf", "f", 150 }, .{ "cg", "g", 75 },  .{ "ch", "h", 150 },
        .{ "ci", "i", 195 }, .{ "cj", "j", 255 }, .{ "cl", "l", 185 }, .{ "cm", "m", 225 },
        .{ "cn", "n", 20 },  .{ "co", "o", 200 }, .{ "cp", "p", 270 }, .{ "cq", "q", 225 },
        .{ "cr", "r", 225 },
    };
    for (cases) |c| try laid.expectX(c[0], c[1], c[2]);
}

test "beside floats an auto margin takes what the room leaves within the other margin as Chrome 158 has it: a block, a table, a picture and an orthogonal flow, right to left, a margin past the room, a negative one; beside them where the room is as wide as its border box, its margins reaching over the floats or past the room" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .c { width: 400px; display: flow-root; margin-bottom: 40px }
        \\.f { float: left; height: 30px; width: 150px } .fr { float: right; height: 30px; width: 150px }
        \\.x { display: flow-root; width: 100px; height: 10px }</style>
        \\<div id=da class=c><div class=f></div><div id=a class=x style="margin-left: auto; margin-right: 50px"></div></div>
        \\<div id=db class=c><div class=f></div><table id=b style="border-spacing: 0; width: 100px; height: 10px; margin-left: auto; margin-right: 50px"></table></div>
        \\<div id=dc class=c><div class=f></div><img id=c style="display: block; width: 100px; height: 10px; margin-left: auto; margin-right: 50px"></div>
        \\<div id=dd class=c style="direction: rtl"><div class=fr style="width: 100px"></div><div id=d class=x style="margin-right: auto; margin-left: 20px"></div></div>
        \\<div id=de class=c><div class=f></div><div id=e class=x style="margin-left: auto; margin-right: 300px"></div></div>
        \\<div id=df class=c><div class=f></div><div id=g class=x style="writing-mode: vertical-rl; margin-left: auto; margin-right: 50px"></div></div>
        \\<div id=dg class=c style="direction: rtl"><div class=fr style="width: 100px"></div><table id=h style="border-spacing: 0; width: 100px; height: 10px; margin-right: auto; margin-left: 20px"></table></div>
        \\<div id=dh class=c><div class=f></div><div id=i class=x style="margin: 0 auto"></div></div>
        \\<div id=di class=c><div class=f></div><div id=j class=x style="margin-left: auto; margin-right: -30px"></div></div>
        \\<div id=dj class=c><div class=f></div><div id=k class=x style="margin-right: 300px"></div></div>
        \\<div id=dk class=c><div class=f></div><div id=l class=x style="margin-left: 320px"></div></div>
        \\<div id=dl class=c><div class=f></div><div id=m class=x style="margin: 0 auto; width: 300px"></div></div>
        \\<div id=dm class=c style="direction: rtl"><div class=fr></div><div id=n class=x style="margin-left: 300px"></div></div>
        \\<div id=dn class=c><div class=f></div><div id=o class=x style="margin-left: auto; margin-right: 300px; width: auto"><div style="width: 50px; height: 5px"></div></div></div>
    );
    defer laid.deinit();
    const Case = struct { []const u8, []const u8, f64 };
    const cases = [_]Case{
        .{ "da", "a", 250 }, .{ "db", "b", 250 }, .{ "dc", "c", 250 }, .{ "dd", "d", 20 },
        .{ "de", "e", 150 }, .{ "df", "g", 250 }, .{ "dg", "h", 20 },  .{ "dh", "i", 225 },
        .{ "di", "j", 300 },
    };
    for (cases) |c| try laid.expectX(c[0], c[1], c[2]);
    // Its margins may reach over the floats and past the room: beside
    // them where the room holds its border box, below them where not.
    try laid.expect("dj", "k", 150, 0, 100);
    try laid.expect("dk", "l", 320, 0, 100);
    try laid.expect("dl", "m", 50, 30, 300);
    try laid.expect("dm", "n", 150, 0, 100);
    try laid.expect("dn", "o", 150, 0, 0);
}

test "beside floats a box of its own formatting context fits as Chrome 158 fits one: where its border box, though it be no wide, stays within the room on the sides floats take - its start margin moving it out of the room where there are none -, its end margin past the room" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } .c { width: 400px; display: flow-root; margin-bottom: 40px }
        \\.f { float: left; height: 30px; width: 150px } .fr { float: right; height: 30px; width: 150px }
        \\.x { display: flow-root; width: 100px; height: 10px } .y { display: flow-root; height: 10px }</style>
        \\<div id=w1 class=c style="width: 100px; direction: rtl"><div style="float:left; width:50px; height:40px;"></div><div id=a style="display:flow-root; height:60px; margin-right:51px;"></div></div>
        \\<div id=w2 class=c style="width: 100px"><div style="float:right; width:50px; height:40px;"></div><div id=b style="display:flow-root; height:60px; margin-left:51px;"></div></div>
        \\<div id=w3 class=c style="width: 100px"><div style="float:left; width:50px; height:40px;"></div><div id=c style="display:flow-root; height:60px; margin-right:51px;"></div></div>
        \\<div id=w4 class=c style="width: 100px; direction: rtl"><div style="float:left; width:50px; height:40px;"></div><div id=d style="display:flow-root; height:60px; width: 0; margin-right:51px;"></div></div>
        \\<div id=w5 class=c style="width: 100px; direction: rtl"><div style="float:left; width:50px; height:40px;"></div><div id=e style="display:flow-root; height:60px; width: 10px; margin-right:51px;"></div></div>
        \\<div id=w6 class=c><div class=f></div><div id=g class=y style="margin-right: 300px"></div></div>
        \\<div id=w7 class=c><div class=f></div><div id=h class=y style="margin-right: 260px"></div></div>
        \\<div id=w8 class=c><div class=f></div><div id=i class=y style="margin-right: 240px"></div></div>
        \\<div id=w9 class=c><div class=f></div><div id=j class=y style="margin-left: 200px"></div></div>
        \\<div id=wa class=c><div class=f></div><div id=k class=y style="margin-left: 410px"></div></div>
        \\<div id=wb class=c><div class=f></div><div id=l class=x style="margin-left: 330px"></div></div>
        \\<div id=wc class=c><div class=f></div><div id=m class=y style="margin-left: auto; margin-right: 260px"></div></div>
        \\<div id=wd class=c style="direction: rtl"><div class=fr></div><div id=n class=y style="margin-left: 260px"></div></div>
        \\<div id=we class=c style="direction: rtl"><div class=fr></div><div id=o class=y style="margin-right: 260px"></div></div>
        \\<div id=wf class=c style="direction: rtl"><div class=f></div><div id=p class=y style="margin-right: 260px"></div></div>
        \\<div id=wg class=c style="direction: rtl"><div class=f></div><div id=q class=x style="margin-right: 300px"></div></div>
        \\<div id=wh class=c><div class=fr></div><div id=r class=x style="margin-left: 300px"></div></div>
        \\<div id=wi class=c><div class=fr></div><div id=s class=y style="margin-left: 260px"></div></div>
    );
    defer laid.deinit();
    const Case = struct { []const u8, []const u8, f64, f64, f64 };
    const cases = [_]Case{
        .{ "w1", "a", 0, 40, 49 },  .{ "w2", "b", 51, 40, 49 }, .{ "w3", "c", 50, 0, 0 },
        .{ "w4", "d", 49, 40, 0 },  .{ "w5", "e", 39, 40, 10 }, .{ "w6", "g", 150, 0, 0 },
        .{ "w7", "h", 150, 0, 0 },  .{ "w8", "i", 150, 0, 10 }, .{ "w9", "j", 200, 0, 200 },
        .{ "wa", "k", 410, 0, 0 },  .{ "wb", "l", 330, 0, 100 }, .{ "wc", "m", 150, 0, 0 },
        .{ "wd", "n", 250, 0, 0 },  .{ "we", "o", 0, 0, 140 },  .{ "wf", "p", 0, 30, 140 },
        .{ "wg", "q", 0, 30, 100 }, .{ "wh", "r", 300, 30, 100 }, .{ "wi", "s", 260, 30, 140 },
    };
    var wrong: usize = 0;
    for (cases) |c| laid.expect(c[0], c[1], c[2], c[3], c[4]) catch {
        wrong += 1;
    };
    try std.testing.expectEqual(@as(usize, 0), wrong);
}

test "HTML's <center> and align laid out as in Chrome 158: a table centred, its cells' text and blocks at their start; a row's align moving its cells' blocks, a th's not; a caption's blocks centred; the same in quirks mode" {
    for ([_][]const u8{ "<!DOCTYPE html>", "" }) |doctype| {
        var buffer: [4096]u8 = undefined;
        const html = try std.fmt.bufPrint(&buffer,
            \\{s}<style>body {{ margin: 0 }} .w {{ width: 400px }} .b {{ width: 50px; height: 10px }} table {{ border-spacing: 0 }} td, th {{ padding: 0 }}</style>
            \\<div class=w id=h1><center><table id=t1 width=300><tr><td><span id=s1>Hi</span><div id=b1 class=b></div></td></tr></table></center></div>
            \\<div class=w id=h2><div align=center><table id=t2 width=300><tr><td><span id=s2>Hi</span><div id=b2 class=b></div></td></tr></table></div></div>
            \\<div class=w id=h4><table width=300><tr align=center><td><span id=s4>Hi</span><div id=b4 class=b></div></td></tr></table></div>
            \\<div class=w id=h5><table width=300><tr><td align=right><span id=s5>Hi</span><div id=b5 class=b></div></td></tr></table></div>
            \\<div class=w id=h6><table width=300><tr><th><span id=s6>Hi</span><div id=b6 class=b></div></th></tr></table></div>
            \\<div class=w id=h7><table width=300><caption align=left><span id=s7>Hi</span><div id=b7 class=b></div></caption><tr><td>x</td></tr></table></div>
            \\<div class=w id=h9><h1 align=center style="margin: 0; font-size: 16px"><span id=s9>Hi</span><div id=b9 class=b></div></h1></div>
            \\<div class=w id=h11><center><ul style="margin: 0"><li><span id=s11>Hi</span><div id=b11 class=b></div></li></ul></center></div>
            \\<div class=w id=h12><div align=right><div style="direction: rtl"><span id=s12>Hi</span><div id=b12 class=b></div></div></div></div>
            \\<div class=w id=h13><center><div style="display: inline-block; width: 200px"><div id=b13 class=b></div></div></center></div>
            \\<div class=w id=h14><center><div id=f14 style="float: left; width: 200px"><div id=b14 class=b></div></div></center><div style="clear: both"></div></div>
            \\<div class=w id=h16><table id=t16 width=300 align=center><tr><td><span id=s16>Hi</span></td></tr></table></div>
            \\<div class=w id=h19><center><img id=b19 style="display: block; width: 50px; height: 10px"></center></div>
        , .{doctype});
        var laid: Laid = undefined;
        try laid.init(html);
        defer laid.deinit();
        const Case = struct { []const u8, []const u8, f64 };
        // "Hi" is 16 pixels across in the test font.
        const cases = [_]Case{
            .{ "h1", "t1", 50 },    .{ "h1", "s1", 50 },    .{ "h1", "b1", 50 },
            .{ "h2", "t2", 50 },    .{ "h2", "s2", 50 },    .{ "h2", "b2", 50 },
            .{ "h4", "s4", 142 },   .{ "h4", "b4", 125 },   .{ "h5", "s5", 284 },
            .{ "h5", "b5", 250 },   .{ "h6", "s6", 142 },   .{ "h6", "b6", 0 },
            .{ "h7", "s7", 142 },   .{ "h7", "b7", 125 },   .{ "h9", "s9", 192 },
            .{ "h9", "b9", 0 },     .{ "h11", "s11", 212 }, .{ "h11", "b11", 195 },
            .{ "h12", "s12", 384 }, .{ "h12", "b12", 350 }, .{ "h13", "b13", 175 },
            .{ "h14", "f14", 0 },   .{ "h14", "b14", 75 },  .{ "h16", "t16", 50 },
            .{ "h16", "s16", 50 },  .{ "h19", "b19", 175 },
        };
        for (cases) |c| try laid.expectX(c[0], c[1], c[2]);
    }
}

test "a line's content put by -webkit-left, -webkit-right and -webkit-center as by left, right and center, in either direction, its last line too" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>body { margin: 0 } div { width: 400px }</style>
        \\<div id=c1 style="text-align: -webkit-center"><span id=s1>Hi</span></div>
        \\<div id=c2 style="text-align: -webkit-right"><span id=s2>Hi</span></div>
        \\<div id=c3 style="text-align: -webkit-left; direction: rtl"><span id=s3>Hi</span></div>
        \\<div id=c4 style="text-align: -webkit-right; direction: rtl"><span id=s4>Hi</span></div>
        \\<div id=c5 style="text-align: -webkit-center; text-align-last: auto; width: 40px">aaaa bb <span id=s5>c</span></div>
        \\<div id=c6 style="text-align: -webkit-center; position: relative; height: 20px"><span id=s6 style="position: absolute">Hi</span></div>
    );
    defer laid.deinit();
    try laid.expectX("c1", "s1", 192);
    try laid.expectX("c2", "s2", 384);
    try laid.expectX("c3", "s3", 0);
    try laid.expectX("c4", "s4", 384);
    // The last line, "bb c" 32 pixels across, in the middle of 40.
    try laid.expectX("c5", "s5", 28);
    // A box positioned absolutely that was inline: where an empty line
    // would begin, in the middle.
    try laid.expectX("c6", "s6", 200);
}

test "a <center>'s and a caption's -webkit-center from the sheet, as Chrome 158 has it: an align of revert or revert-layer goes back to it, unset and inherit to the parent's, initial to start; an author's revert too; a div's align reverted to what it inherits" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><style>.r { text-align: right } .rv { text-align: revert } .rl { text-align: revert-layer }</style>
        \\<div class=r>
        \\<center id=c1 align=revert></center><center id=c2 align=revert-layer></center><center id=c3 align=unset></center><center id=c4 align=initial></center>
        \\<center id=c5 align=inherit></center><center id=c6 class=rv></center><center id=c7 class=rl></center><center id=c8 align=left class=rv></center>
        \\<table><caption id=k1 class=rv>x</caption><caption id=k2 align=right>x</caption></table>
        \\<table><caption id=k3 style="text-align: unset">x</caption></table>
        \\<div id=d1 align=revert></div><div id=d2 align=center class=rv></div>
        \\</div>
    );
    defer laid.deinit();
    try laid.expectAlign("c1", .webkit_center);
    try laid.expectAlign("c2", .webkit_center);
    try laid.expectAlign("c3", .right);
    try laid.expectAlign("c4", .start);
    try laid.expectAlign("c5", .right);
    try laid.expectAlign("c6", .webkit_center);
    try laid.expectAlign("c7", .webkit_center);
    try laid.expectAlign("c8", .webkit_center);
    try laid.expectAlign("k1", .webkit_center);
    try laid.expectAlign("k2", .webkit_center);
    try laid.expectAlign("k3", .right);
    try laid.expectAlign("d1", .right);
    try laid.expectAlign("d2", .right);
}
