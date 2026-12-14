// SPDX-License-Identifier: MIT
//! Host tests of diskfont.library 1.26's fallbacks asked as the text was
//! asked (`DFA_FallbackWeight`, `DFA_FallbackSynthesis`), on the rig of
//! tests/diskfont.zig.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const fontfile = diskfont.fontfile;
const host = @import("host_rom");
const kexec = host.exec;
const rigs = @import("diskfont.zig");
const Rig = rigs.Rig;

const testing = std.testing;
const TagItem = sdk.utility.TagItem;

test "revision 26: a face's fallbacks asked at the weight asked and made bold only where font-synthesis lets them be, as Chrome falls back; described where not the defaults and found again only so" {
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

    // The test font - 1000 units to the em, every advance 600 -: "pair"
    // a regular face, a bold one and an italic one, a file each; "mid" a
    // face of 500 alone; and "ex", a regular alone, to fall back to,
    // whose glyphs are 'X' to 'Z'.
    const tt = @import("../../truetype/tests/truetype.zig");
    var out: tt.Out = .{};
    tt.buildFaceAt(&out, 0, 'A');
    const dir = rig.dosLib().CreateDir("FONTS:pair") orelse return error.NoDir;
    rig.dosLib().UnLock(dir);
    try rig.write("FONTS:pair/regular.ttf", out.bytes[0..out.len]);
    try rig.write("FONTS:pair/bold.ttf", out.bytes[0..out.len]);
    try rig.write("FONTS:pair/italic.ttf", out.bytes[0..out.len]);
    try rigs.writeContents(&rig, "pair.font", "Pair Sans", &.{
        fontfile.outlineEntry("pair/regular.ttf", graphics.FS_NORMAL, .{}, 0, 400, 1000),
        fontfile.outlineEntry("pair/bold.ttf", graphics.FSF_BOLD, .{}, 0, 700, 1000),
        fontfile.outlineEntry("pair/italic.ttf", graphics.FSF_ITALIC, .{}, 0, 400, 1000),
    });
    try rigs.writeContents(&rig, "mid.font", "Mid Sans", &.{
        fontfile.outlineEntry("pair/regular.ttf", graphics.FS_NORMAL, .{}, 0, 500, 1000),
    });
    try rig.writeFallbackFamilies();
    try rigs.writeOutlineFamilyAt(&rig, "ex", 0, 'X');
    try rig.writePrefs("DEFAULT=pair.font/14 FALLBACK=ex.font\n");
    const em = 40 * 64;

    // 700 asked of "pair", bold may be made: the bold face, which falls
    // back to ex.font's regular drawn bolder - asked at 700, which it
    // says - and its image bold, so graphics draws no bold of its own
    // over it under the bold line: 'X' takes its 24 pixels, as Chrome
    // sets it.
    const bold_tags = [_]TagItem{ .{ .tag = diskfont.DFA_Weight, .data = 700 }, .{ .tag = diskfont.DFA_Em, .data = em }, .{} };
    const bold = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 40, .tags = &bold_tags }) orelse return error.NoFont;
    try testing.expectEqual(@as(?usize, 700), rigs.tagOf(bold, diskfont.DFA_Weight));
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(bold, diskfont.DFA_FallbackWeight));
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(bold, diskfont.DFA_FallbackSynthesis));
    const ex_bolder = bold.fallback orelse return error.NoFallback;
    try testing.expectEqualStrings("ex.font", rigs.nameOf(ex_bolder));
    try testing.expectEqual(@as(?usize, 1), rigs.tagOf(ex_bolder, diskfont.DFA_Embolden));
    try testing.expectEqual(@as(?usize, 400), rigs.tagOf(ex_bolder, diskfont.DFA_Weight));
    try testing.expectEqual(@as(?usize, 700), rigs.tagOf(ex_bolder, diskfont.DFA_FallbackWeight));
    try testing.expect(ex_bolder.image.style & graphics.FSF_BOLD != 0);
    try testing.expectEqual(@as(i32, 24), try rigs.lengthIn(&rig, bold, "X"));
    try testing.expectEqual(@as(i32, 48), try rigs.lengthIn(&rig, bold, "AX"));

    // (a) The same with `font-synthesis-weight: none`: the bold face
    // again, described by the synthesis asked, falling back to ex.font's
    // regular as it is - not drawn bolder, and its image bold so that
    // graphics makes no bold of it either.
    const no_bold_tags = [_]TagItem{
        .{ .tag = diskfont.DFA_Weight, .data = 700 },
        .{ .tag = diskfont.DFA_FallbackSynthesis, .data = graphics.FSF_ITALIC },
        .{ .tag = diskfont.DFA_Em, .data = em },
        .{},
    };
    const no_bold = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 40, .tags = &no_bold_tags }) orelse return error.NoFont;
    try testing.expect(no_bold != bold);
    try testing.expectEqual(@as(?usize, 700), rigs.tagOf(no_bold, diskfont.DFA_Weight));
    try testing.expectEqual(@as(?usize, graphics.FSF_ITALIC), rigs.tagOf(no_bold, diskfont.DFA_FallbackSynthesis));
    const ex_plain = no_bold.fallback orelse return error.NoFallback;
    try testing.expectEqualStrings("ex.font", rigs.nameOf(ex_plain));
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(ex_plain, diskfont.DFA_Embolden));
    try testing.expectEqual(@as(?usize, 700), rigs.tagOf(ex_plain, diskfont.DFA_FallbackWeight));
    try testing.expectEqual(@as(?usize, graphics.FSF_ITALIC), rigs.tagOf(ex_plain, diskfont.DFA_FallbackSynthesis));
    try testing.expect(ex_plain.image.style & graphics.FSF_BOLD != 0);
    try testing.expectEqual(@as(i32, 24), try rigs.lengthIn(&rig, no_bold, "X"));
    try testing.expect(try rigs.inkIn(&rig, @constCast(ex_plain), "X") < try rigs.inkIn(&rig, @constCast(ex_bolder), "X"));
    // Found again only by a request that asks the same, here and by its
    // description.
    const again = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 40, .tags = &no_bold_tags }) orelse return error.NoFont;
    try testing.expectEqual(no_bold, again);
    const described = graphics.TextAttr{ .name = no_bold.node.name.?, .y_size = no_bold.image.height, .style = no_bold.image.style, .flags = no_bold.image.flags | no_bold.flags, .tags = no_bold.tags };
    const of_graphics = gb.OpenFont(&described) orelse return error.NoFont;
    try testing.expectEqual(no_bold, of_graphics);

    // (b) 700 asked of "mid", whose face is 500: that face, as it is - not
    // more than 200 lighter -, saying its fallbacks are asked at 700, and
    // falling back to ex.font drawn bolder: the one the bold face falls
    // back to. 500 asked of it: the same face, its fallbacks at 500 and
    // so ex.font as it is.
    const mid = dfb.OpenDiskFont(&.{ .name = "mid.font", .y_size = 40, .tags = &bold_tags }) orelse return error.NoFont;
    try testing.expectEqual(@as(?usize, 500), rigs.tagOf(mid, diskfont.DFA_Weight));
    try testing.expectEqual(@as(?usize, 700), rigs.tagOf(mid, diskfont.DFA_FallbackWeight));
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(mid, diskfont.DFA_Embolden));
    try testing.expectEqual(ex_bolder, mid.fallback.?);
    const mid_500_tags = [_]TagItem{ .{ .tag = diskfont.DFA_Weight, .data = 500 }, .{ .tag = diskfont.DFA_Em, .data = em }, .{} };
    const mid_500 = dfb.OpenDiskFont(&.{ .name = "mid.font", .y_size = 40, .tags = &mid_500_tags }) orelse return error.NoFont;
    try testing.expect(mid_500 != mid);
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(mid_500, diskfont.DFA_FallbackWeight));
    const ex_500 = mid_500.fallback orelse return error.NoFallback;
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(ex_500, diskfont.DFA_Embolden));
    // Its own face, the regular, its fallbacks asked at 500 still.
    try testing.expectEqual(@as(?usize, 400), rigs.tagOf(ex_500, diskfont.DFA_Weight));
    try testing.expectEqual(@as(?usize, 500), rigs.tagOf(ex_500, diskfont.DFA_FallbackWeight));
    try testing.expect(ex_500.image.style & graphics.FSF_BOLD == 0);
    // The fallback weight asked for itself, apart from the face's.
    const mid_asked_tags = [_]TagItem{
        .{ .tag = diskfont.DFA_Weight, .data = 500 },
        .{ .tag = diskfont.DFA_FallbackWeight, .data = 700 },
        .{ .tag = diskfont.DFA_Em, .data = em },
        .{},
    };
    const mid_asked = dfb.OpenDiskFont(&.{ .name = "mid.font", .y_size = 40, .tags = &mid_asked_tags }) orelse return error.NoFont;
    try testing.expectEqual(mid, mid_asked);

    // Italic asked of "pair", italic may not be made: the italic face,
    // falling back to ex.font's regular, which says it is italic so that
    // graphics leans it no more than Chrome does.
    const italic_tags = [_]TagItem{
        .{ .tag = diskfont.DFA_Italic, .data = 1 },
        .{ .tag = diskfont.DFA_FallbackSynthesis, .data = graphics.FSF_BOLD },
        .{ .tag = diskfont.DFA_Em, .data = em },
        .{},
    };
    const italic = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 40, .tags = &italic_tags }) orelse return error.NoFont;
    try testing.expectEqual(@as(?usize, 1), rigs.tagOf(italic, diskfont.DFA_Italic));
    try testing.expect(italic.image.style & graphics.FSF_ITALIC != 0);
    const ex_upright = italic.fallback orelse return error.NoFallback;
    try testing.expectEqual(@as(?usize, 0), rigs.tagOf(ex_upright, diskfont.DFA_Italic));
    try testing.expectEqual(@as(?usize, graphics.FSF_BOLD), rigs.tagOf(ex_upright, diskfont.DFA_FallbackSynthesis));
    try testing.expect(ex_upright.image.style & graphics.FSF_ITALIC != 0);
    try testing.expect(ex_upright.image.style & graphics.FSF_BOLD == 0);
    // Italic that may be made: ex.font's regular as it is, which graphics
    // leans under the italic line.
    const leaned_tags = [_]TagItem{ .{ .tag = diskfont.DFA_Italic, .data = 1 }, .{ .tag = diskfont.DFA_Em, .data = em }, .{} };
    const leaned = dfb.OpenDiskFont(&.{ .name = "pair.font", .y_size = 40, .tags = &leaned_tags }) orelse return error.NoFont;
    try testing.expect(leaned != italic);
    const ex_leaned = leaned.fallback orelse return error.NoFallback;
    try testing.expect(ex_leaned.image.style & graphics.FSF_ITALIC == 0);
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(ex_leaned, diskfont.DFA_FallbackSynthesis));

    for ([_]*graphics.TextFont{ bold, no_bold, again, of_graphics, mid, mid_500, mid_asked, italic, leaned }) |one| gb.CloseFont(one);
}
