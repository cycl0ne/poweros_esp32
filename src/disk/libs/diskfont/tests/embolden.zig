// SPDX-License-Identifier: MIT
//! Host tests of diskfont.library 1.25's faces drawn bolder than their
//! outline (`DFA_Embolden`), on the rig of tests/diskfont.zig.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const fontimage = graphics.fontimage;
const fontfile = diskfont.fontfile;
const host = @import("host_rom");
const kexec = host.exec;
const rigs = @import("diskfont.zig");
const Rig = rigs.Rig;
const _embolden = @import("../font/_embolden.zig");

const testing = std.testing;

test {
    _ = _embolden;
}

test "revision 25: DFA_Embolden - a face drawn bolder by Skia's pen, its advances, line and measures its own; described by the tag and found again only with it; a bold face's fallbacks drawn bolder where lighter than 600" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    try testing.expect(rig.dfb.lib().revision >= 24);
    const truetype_init = @import("../../truetype/truetype_init.zig");
    const lib = kexec.InitResident(kexec.SysBase, &truetype_init.truetype_library_tag, null) orelse return error.NoTrueType;
    const truetype_lib: *exec.Library = @ptrCast(@alignCast(lib));
    defer _ = rig.sysLib().RemLibrary(truetype_lib);
    const dfb = rig.dfb;
    const gb = rig.graphicsLib();
    const TagItem = sdk.utility.TagItem;

    // The test font - 1000 units to the em, 'A' a square 500 units wide
    // and 700 tall, every advance 600 -: a regular face and a bold one,
    // a file each; and a family of it alone, with no bold, to fall back
    // to, whose glyphs are 'X' to 'Z'.
    const tt = @import("../../truetype/tests/truetype.zig");
    var out: tt.Out = .{};
    tt.buildFaceAt(&out, 0, 'A');
    const dir = rig.dosLib().CreateDir("FONTS:pair") orelse return error.NoDir;
    rig.dosLib().UnLock(dir);
    try rig.write("FONTS:pair/regular.ttf", out.bytes[0..out.len]);
    try rig.write("FONTS:pair/bold.ttf", out.bytes[0..out.len]);
    try rigs.writeContents(&rig, "pair.font", "Pair Sans", &.{
        fontfile.outlineEntry("pair/regular.ttf", graphics.FS_NORMAL, .{}, 0, 400, 1000),
        fontfile.outlineEntry("pair/bold.ttf", graphics.FSF_BOLD, .{}, 0, 700, 1000),
    });
    try rig.writeFallbackFamilies();
    try rigs.writeOutlineFamilyAt(&rig, "ex", 0, 'X');
    try rig.writePrefs("DEFAULT=pair.font/14 FALLBACK=ex.font\n");

    // 40 pixels to the em: 'A' 20 pixels wide and 28 tall on a baseline
    // 32 rows down a line of 40, its advance 24.
    const plain_tags = [_]TagItem{ .{ .tag = diskfont.DFA_Em, .data = 40 * 64 }, .{} };
    const bolder_tags = [_]TagItem{ .{ .tag = diskfont.DFA_Em, .data = 40 * 64 }, .{ .tag = diskfont.DFA_Embolden, .data = 1 }, .{} };
    const plain = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 40, .tags = &plain_tags }) orelse return error.NoFont;
    const bolder = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 40, .tags = &bolder_tags }) orelse return error.NoFont;
    try testing.expect(bolder != plain);

    // Described by the tag, the regular face as it is drawn.
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(plain, diskfont.DFA_Embolden));
    try testing.expectEqual(@as(?usize, 1), rigs.tagOf(bolder, diskfont.DFA_Embolden));
    try testing.expectEqual(@as(?usize, 400), rigs.tagOf(bolder, diskfont.DFA_Weight));
    // Found again with it, and by its description, and only so.
    const again = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 40, .tags = &bolder_tags }) orelse return error.NoFont;
    try testing.expectEqual(bolder, again);
    const plain_again = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 40, .tags = &plain_tags }) orelse return error.NoFont;
    try testing.expectEqual(plain, plain_again);
    const described = graphics.TextAttr{ .name = bolder.node.name.?, .y_size = bolder.image.height, .style = bolder.image.style, .flags = bolder.image.flags | bolder.flags, .tags = bolder.tags };
    const of_graphics = gb.OpenFont(&described) orelse return error.NoFont;
    try testing.expectEqual(bolder, of_graphics);

    // Its line and advances are the plain face's.
    try testing.expectEqual(plain.image.height, bolder.image.height);
    try testing.expectEqual(plain.image.baseline, bolder.image.baseline);
    try testing.expectEqual(try rigs.lengthIn(&rig, plain, "AAB"), try rigs.lengthIn(&rig, bolder, "AAB"));

    // 'A' grown by half the pen at 40 pixels, 1.25 / 2, on every side:
    // from -0.625 to 20.625 across and from 3.375 to 32.625 down - a
    // pixel more each way, its edges 0.625 covered (9 fifteenths), its
    // corners 0.39 (6).
    var pixels: [1024]u8 = undefined;
    const hook = bolder.render.?;
    var request = graphics.GlyphRequest{ .which = 'A', .pixels = &pixels, .room = pixels.len };
    try testing.expectEqual(graphics.GLYPH_OK, hook.entry.?(hook, bolder, &request));
    try testing.expectEqual(fontimage.Kind.alpha4, request.kind);
    try testing.expectEqual(@as(i16, -1), request.glyph.left);
    try testing.expectEqual(@as(i16, 3), request.glyph.top);
    try testing.expectEqual(@as(u16, 22), request.glyph.width);
    try testing.expectEqual(@as(u16, 30), request.glyph.rows);
    try testing.expectEqual(@as(i16, 24), request.glyph.advance);
    try testing.expectEqual(@as(u16, 11), request.glyph.pitch);
    try testing.expectEqual(@as(u32, 11 * 30), request.size);
    // The top row: a corner, the edge, a corner.
    try testing.expectEqual(@as(u8, 0x69), pixels[0]);
    try testing.expectEqual(@as(u8, 0x96), pixels[10]);
    // A row inside: the edge, then whole pixels.
    try testing.expectEqual(@as(u8, 0x9F), pixels[11 * 5]);
    try testing.expectEqual(@as(u8, 0xF9), pixels[11 * 5 + 10]);
    // The plain face's 'A' as truetype.library renders it.
    const plain_hook = plain.render.?;
    var plain_request = graphics.GlyphRequest{ .which = 'A', .pixels = &pixels, .room = pixels.len };
    try testing.expectEqual(graphics.GLYPH_OK, plain_hook.entry.?(plain_hook, plain, &plain_request));
    try testing.expectEqual(@as(i16, 0), plain_request.glyph.left);
    try testing.expectEqual(@as(i16, 4), plain_request.glyph.top);
    try testing.expectEqual(@as(u16, 20), plain_request.glyph.width);
    try testing.expectEqual(@as(i16, 24), plain_request.glyph.advance);
    // Too little room: what it needs, as RenderGlyph answers.
    var small: [8]u8 = undefined;
    var short = graphics.GlyphRequest{ .which = 'A', .pixels = &small, .room = small.len };
    try testing.expectEqual(graphics.GLYPH_ROOM, hook.entry.?(hook, bolder, &short));
    try testing.expectEqual(@as(u32, 11 * 30), short.size);
    // A character it has no glyph for is the fallbacks'.
    var none = graphics.GlyphRequest{ .which = 'Q', .pixels = &pixels, .room = pixels.len };
    try testing.expectEqual(graphics.GLYPH_NONE, hook.entry.?(hook, bolder, &none));

    // Drawn, it is heavier than the plain face.
    const em_20 = [_]TagItem{ .{ .tag = diskfont.DFA_Em, .data = 20 * 64 }, .{} };
    const em_20_bolder = [_]TagItem{ .{ .tag = diskfont.DFA_Em, .data = 20 * 64 }, .{ .tag = diskfont.DFA_Embolden, .data = 1 }, .{} };
    const small_plain = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 20, .tags = &em_20 }) orelse return error.NoFont;
    const small_bolder = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 20, .tags = &em_20_bolder }) orelse return error.NoFont;
    try testing.expect(try rigs.inkIn(&rig, small_bolder, "A") > try rigs.inkIn(&rig, small_plain, "A"));

    // The fallbacks, asked at the weight the text was asked at - since
    // 1.26 `DFA_FallbackWeight`, `DFA_Weight`'s where it is not given:
    // of the plain face and of the face drawn bolder, asked at 400,
    // ex.font as it is; of the bold face, asked at 700, ex.font's face
    // nearest 700, its regular, drawn bolder in its turn. (In 1.25 the
    // face drawn bolder fell back to bold faces whatever was asked.)
    const ex_plain = plain.fallback orelse return error.NoFallback;
    try testing.expectEqualStrings("ex.font", rigs.nameOf(ex_plain));
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(ex_plain, diskfont.DFA_Embolden));
    try testing.expectEqual(ex_plain, bolder.fallback.?);
    const heavy = [_]TagItem{ .{ .tag = diskfont.DFA_Weight, .data = 700 }, .{ .tag = diskfont.DFA_Em, .data = 40 * 64 }, .{} };
    const bold = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 40, .tags = &heavy }) orelse return error.NoFont;
    try testing.expectEqual(@as(?usize, 700), rigs.tagOf(bold, diskfont.DFA_Weight));
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(bold, diskfont.DFA_Embolden));
    const ex_bolder = bold.fallback orelse return error.NoFallback;
    try testing.expectEqualStrings("ex.font", rigs.nameOf(ex_bolder));
    try testing.expectEqual(@as(?usize, 1), rigs.tagOf(ex_bolder, diskfont.DFA_Embolden));
    try testing.expectEqual(@as(?usize, 400), rigs.tagOf(ex_bolder, diskfont.DFA_Weight));
    // Its 'X' grown as the face's 'A' is, its advance ex.font's own.
    const ex_hook = ex_bolder.render.?;
    var ex_request = graphics.GlyphRequest{ .which = 'X', .pixels = &pixels, .room = pixels.len };
    try testing.expectEqual(graphics.GLYPH_OK, ex_hook.entry.?(ex_hook, @constCast(ex_bolder), &ex_request));
    try testing.expectEqual(@as(u16, 22), ex_request.glyph.width);
    try testing.expectEqual(@as(i16, 24), ex_request.glyph.advance);

    // A family of bitmaps alone is drawn as it is.
    const bitmap_tags = [_]TagItem{ .{ .tag = diskfont.DFA_Em, .data = 16 * 64 }, .{ .tag = diskfont.DFA_Embolden, .data = 1 }, .{} };
    const sized = dfb.OpenDiskFont(&.{ .name = "test.font", .y_size = 99, .tags = &bitmap_tags }) orelse return error.NoFont;
    try testing.expectEqual(@as(u16, 16), sized.image.height);
    try testing.expect(sized.tags == null);

    for ([_]*graphics.TextFont{ plain, bolder, again, plain_again, of_graphics, small_plain, small_bolder, bold, sized }) |one| gb.CloseFont(one);
}
