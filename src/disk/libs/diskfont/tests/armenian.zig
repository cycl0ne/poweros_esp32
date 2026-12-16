// SPDX-License-Identifier: MIT
//! Host tests of Noto Sans Armenian as the 64-bit disks carry it
//! (`FONTS:armenian` and `armenian-bold`, scripts/fetch-fonts.sh's
//! release 2.008 without the hinting) and as their font.prefs names it
//! among the fallbacks, on the rig of tests/diskfont.zig: a text in a
//! font that has no Armenian letter draws them from it, at the advances
//! Chrome 159.0.8154.58 sets them at on Linux where fontconfig gives it
//! Noto Sans Armenian; and a bold text draws them from its regular face
//! made bold, as Chrome does (diskfont.library 1.27), not from its bold
//! face. Skipped where the fonts were not fetched.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const fontfile = diskfont.fontfile;
const host = @import("host_rom");
const kexec = host.exec;
const rigs = @import("diskfont.zig");
const test_options = @import("test_options");
const Rig = rigs.Rig;

const testing = std.testing;
const TagItem = sdk.utility.TagItem;

/// The disk's fallbacks, as src/disk/prefs/env-archive/Sys/font.prefs
/// names them: the families the rig has not are passed over.
const disk_fallbacks = "FALLBACK=devanagari.font,arabic.font,armenian.font,cjk-jp.font,emoji.font";

/// A fetched Noto font file, read whole; null where it was not fetched.
fn fetched(name: []const u8) ?[]u8 {
    return fetchedIn("noto", name);
}

/// A fetched font file of the drawer `drawer` of toolchain/fonts.
fn fetchedIn(drawer: []const u8, name: []const u8) ?[]u8 {
    if (test_options.fonts_dir.len == 0) return null;
    const path = std.fmt.allocPrint(testing.allocator, "{s}/{s}/{s}", .{ test_options.fonts_dir, drawer, name }) catch return null;
    defer testing.allocator.free(path);
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(1 << 20)) catch null;
}

/// How far `text` moves the point in `font`, in 64ths of a pixel.
fn length64(rig: *Rig, font: *graphics.TextFont, text: []const u8) !i32 {
    var pixels: [16 * 16 * 2]u8 = @splat(0);
    var surface = sdk.rtg.Surface{ .pixels = &pixels, .width = 16, .height = 16, .pitch = 32, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) },
        // Set from advances finer than a pixel, as html.library sets a page.
        .{ .tag = graphics.RPTAG_FractionalText, .data = 1 },
        .{},
    };
    const rp = rig.graphicsLib().CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    defer rig.graphicsLib().FreeRastPort(rp);
    return rig.graphicsLib().TextLength64(rp, text.ptr, @intCast(text.len));
}

/// The texts of the Armenian list markers at 1 and 12 - `lower-armenian`
/// and `upper-armenian` (`armenian`) - without their suffix, and how
/// wide Chrome 159 sets them at 20 pixels in 64ths: its inside marker's
/// width less the suffix's `. `, which Liberation Serif sets at 10
/// pixels. Chrome sums the float advances and rounds up to a 64th once;
/// a size here rounds each glyph's to a 64th, so a pair may come out a
/// 64th short.
const markers = [_]struct { text: []const u8, chrome: i32 }{
    .{ .text = "ա", .chrome = 1178 }, // 18.40625
    .{ .text = "ժբ", .chrome = 1544 }, // 24.125
    .{ .text = "Ա", .chrome = 1064 }, // 16.625
    .{ .text = "ԺԲ", .chrome = 1871 }, // 29.234375
};

test "Noto Sans Armenian (FONTS:armenian): Armenian drawn from it in a font that has none, at Chrome 159's advances; a bold text from its regular face made bold (1.27), as Chrome falls back" {
    const regular = fetched("NotoSansArmenian-Regular.ttf") orelse return error.SkipZigTest;
    defer testing.allocator.free(regular);
    const bold_file = fetched("NotoSansArmenian-Bold.ttf") orelse return error.SkipZigTest;
    defer testing.allocator.free(bold_file);

    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    // Room for two faces of the font and their sizes, plain and bolder.
    try rig.lend();
    const truetype_init = @import("../../truetype/truetype_init.zig");
    const lib = kexec.InitResident(kexec.SysBase, &truetype_init.truetype_library_tag, null) orelse return error.NoTrueType;
    const truetype_lib: *exec.Library = @ptrCast(@alignCast(lib));
    defer _ = rig.sysLib().RemLibrary(truetype_lib);
    // truetypeshaping.library: a size of a font with layout tables shapes
    // its text, and answers in 64ths, as on the machine.
    const shaping_init = @import("../../truetypeshaping/truetypeshaping_init.zig");
    const made_shaping = kexec.InitResident(kexec.SysBase, &shaping_init.truetypeshaping_library_tag, null) orelse return error.NoShaping;
    const shaping_lib: *exec.Library = @ptrCast(@alignCast(made_shaping));
    defer _ = rig.sysLib().RemLibrary(shaping_lib);
    const dfb = rig.dfb;
    const gb = rig.graphicsLib();

    // The text's family: the test font, a regular and a bold face, 'A'
    // to 'C' and no Armenian letter.
    const tt = @import("../../truetype/tests/truetype.zig");
    var out: tt.Out = .{};
    tt.buildFaceAt(&out, 0, 'A');
    const latin_dir = rig.dosLib().CreateDir("FONTS:latin") orelse return error.NoDir;
    rig.dosLib().UnLock(latin_dir);
    try rig.write("FONTS:latin/regular.ttf", out.bytes[0..out.len]);
    try rig.write("FONTS:latin/bold.ttf", out.bytes[0..out.len]);
    try rigs.writeContents(&rig, "latin.font", "Latin Sans", &.{
        fontfile.outlineEntry("latin/regular.ttf", graphics.FS_NORMAL, .{}, 0, 400, 1000),
        fontfile.outlineEntry("latin/bold.ttf", graphics.FSF_BOLD, .{}, 0, 700, 1000),
    });
    // FONTS:armenian and its bold face's family, as the disks have them.
    try rig.writeFallbackFamilies();
    for ([_][*:0]const u8{ "FONTS:armenian", "FONTS:armenian-bold" }) |name| {
        const made = rig.dosLib().CreateDir(name) orelse return error.NoDir;
        rig.dosLib().UnLock(made);
    }
    try rig.write("FONTS:armenian/NotoSansArmenian-Regular.ttf", regular);
    try rig.write("FONTS:armenian-bold/NotoSansArmenian-Bold.ttf", bold_file);
    try rigs.writeContents(&rig, "armenian.font", "Noto Sans Armenian", &.{
        fontfile.outlineEntry("armenian/NotoSansArmenian-Regular.ttf", graphics.FS_NORMAL, .{}, 0, 400, 1000),
    });
    try rigs.writeContents(&rig, "armenian-bold.font", "Noto Sans Armenian", &.{
        fontfile.outlineEntry("armenian-bold/NotoSansArmenian-Bold.ttf", graphics.FSF_BOLD, .{}, 0, 700, 1000),
    });
    try rig.writePrefs("DEFAULT=latin.font/14 " ++ disk_fallbacks ++ "\n");

    // A page that names the family finds it by the name its fonts give.
    var family: [64]u8 = undefined;
    try testing.expect(dfb.FindFamily("Noto Sans Armenian", &family, family.len));
    try testing.expectEqualStrings("armenian.font", std.mem.sliceTo(&family, 0));

    // A face of the text's family at an em of 20 pixels: its fallback is
    // FONTS:armenian, the first of the list the disk has.
    const em = 20 * 64;
    const plain_tags = [_]TagItem{ .{ .tag = diskfont.DFA_Em, .data = em }, .{} };
    const plain = dfb.OpenDiskFont(&.{ .name = "latin.font", .y_size = 20, .tags = &plain_tags }) orelse return error.NoFont;
    defer gb.CloseFont(plain);
    const armenian = plain.fallback orelse return error.NoFallback;
    try testing.expectEqualStrings("armenian.font", rigs.nameOf(armenian));
    try testing.expectEqual(@as(?usize, 400), rigs.tagOf(armenian, diskfont.DFA_Weight));
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(armenian, diskfont.DFA_Embolden));
    // The markers' letters, as wide as Chrome sets them.
    for (markers) |m| {
        const width = try length64(&rig, plain, m.text);
        if (width > m.chrome or width < m.chrome - 1) {
            std.debug.print("{s}: {d} 64ths, Chrome 159 {d}\n", .{ m.text, width, m.chrome });
            return error.TestUnexpectedResult;
        }
    }
    // The ligatures and the dram sign are its own too.
    try testing.expect(try length64(&rig, plain, "\u{FB13}\u{58F}") > 0);

    // Bold: the text's bold face, whose fallback is Noto Sans Armenian's
    // regular face drawn bolder - not armenian-bold -, its advances the
    // regular's: Chrome 159 sets a bold `ռմլդ` as wide as a regular one
    // (42.046875 both), in NotoSansArmenian-Regular made bold.
    const bold_tags = [_]TagItem{ .{ .tag = diskfont.DFA_Weight, .data = 700 }, .{ .tag = diskfont.DFA_Em, .data = em }, .{} };
    const bold = dfb.OpenDiskFont(&.{ .name = "latin.font", .y_size = 20, .tags = &bold_tags }) orelse return error.NoFont;
    defer gb.CloseFont(bold);
    try testing.expectEqual(@as(?usize, 700), rigs.tagOf(bold, diskfont.DFA_Weight));
    const made_bold = bold.fallback orelse return error.NoFallback;
    try testing.expectEqualStrings("armenian.font", rigs.nameOf(made_bold));
    try testing.expectEqual(@as(?usize, 400), rigs.tagOf(made_bold, diskfont.DFA_Weight));
    try testing.expectEqual(@as(?usize, 1), rigs.tagOf(made_bold, diskfont.DFA_Embolden));
    try testing.expect(made_bold.image.style & graphics.FSF_BOLD != 0);
    for (markers) |m| {
        try testing.expectEqual(try length64(&rig, plain, m.text), try length64(&rig, bold, m.text));
    }
    try testing.expect(try rigs.inkIn(&rig, @constCast(made_bold), "\u{561}") > try rigs.inkIn(&rig, @constCast(armenian), "\u{561}"));

    // Bold that may not be made (`font-synthesis-weight: none`): the
    // regular face as it is, which Chrome draws so too.
    const no_bold_tags = [_]TagItem{
        .{ .tag = diskfont.DFA_Weight, .data = 700 },
        .{ .tag = diskfont.DFA_FallbackSynthesis, .data = graphics.FSF_ITALIC },
        .{ .tag = diskfont.DFA_Em, .data = em },
        .{},
    };
    const no_bold = dfb.OpenDiskFont(&.{ .name = "latin.font", .y_size = 20, .tags = &no_bold_tags }) orelse return error.NoFont;
    defer gb.CloseFont(no_bold);
    const as_it_is = no_bold.fallback orelse return error.NoFallback;
    try testing.expectEqualStrings("armenian.font", rigs.nameOf(as_it_is));
    try testing.expectEqual(@as(?usize, 400), rigs.tagOf(as_it_is, diskfont.DFA_Weight));
    try testing.expectEqual(@as(?usize, null), rigs.tagOf(as_it_is, diskfont.DFA_Embolden));
}

test "graphics.library 0.70: the Armenian list marker of 10000, `ա` and U+0302, drawn in Liberation Serif with the glyph of the letter it lacks, as Chrome 159 draws it - not the letter from Noto Sans Armenian and the mark from Liberation Serif" {
    const regular = fetched("NotoSansArmenian-Regular.ttf") orelse return error.SkipZigTest;
    defer testing.allocator.free(regular);
    const serif = fetchedIn("liberation-fonts-ttf-2.1.5", "LiberationSerif-Regular.ttf") orelse return error.SkipZigTest;
    defer testing.allocator.free(serif);

    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    try rig.lend();
    const truetype_init = @import("../../truetype/truetype_init.zig");
    const lib = kexec.InitResident(kexec.SysBase, &truetype_init.truetype_library_tag, null) orelse return error.NoTrueType;
    const truetype_lib: *exec.Library = @ptrCast(@alignCast(lib));
    defer _ = rig.sysLib().RemLibrary(truetype_lib);
    const shaping_init = @import("../../truetypeshaping/truetypeshaping_init.zig");
    const made_shaping = kexec.InitResident(kexec.SysBase, &shaping_init.truetypeshaping_library_tag, null) orelse return error.NoShaping;
    const shaping_lib: *exec.Library = @ptrCast(@alignCast(made_shaping));
    defer _ = rig.sysLib().RemLibrary(shaping_lib);
    const dfb = rig.dfb;
    const gb = rig.graphicsLib();

    try rig.writeFallbackFamilies();
    for ([_][*:0]const u8{ "FONTS:serif", "FONTS:armenian" }) |name| {
        const made = rig.dosLib().CreateDir(name) orelse return error.NoDir;
        rig.dosLib().UnLock(made);
    }
    try rig.write("FONTS:serif/LiberationSerif-Regular.ttf", serif);
    try rigs.writeContents(&rig, "serif.font", "Liberation Serif", &.{
        fontfile.outlineEntry("serif/LiberationSerif-Regular.ttf", graphics.FS_NORMAL, .{}, 0, 400, 1000),
    });
    try rig.write("FONTS:armenian/NotoSansArmenian-Regular.ttf", regular);
    try rigs.writeContents(&rig, "armenian.font", "Noto Sans Armenian", &.{
        fontfile.outlineEntry("armenian/NotoSansArmenian-Regular.ttf", graphics.FS_NORMAL, .{}, 0, 400, 1000),
    });
    try rig.writePrefs("DEFAULT=serif.font/14 " ++ disk_fallbacks ++ "\n");

    const em = 20 * 64;
    const tags = [_]TagItem{ .{ .tag = diskfont.DFA_Em, .data = em }, .{} };
    const font = dfb.OpenDiskFont(&.{ .name = "serif.font", .y_size = 20, .tags = &tags }) orelse return error.NoFont;
    defer gb.CloseFont(font);
    try testing.expectEqualStrings("armenian.font", rigs.nameOf(font.fallback orelse return error.NoFallback));
    // `ա` alone is Noto Sans Armenian's, 18.40625 pixels in Chrome.
    try testing.expectEqual(@as(i32, 1178), try length64(&rig, font, "\u{561}"));
    // With U+0302, which Noto Sans Armenian has not, Liberation Serif's:
    // its .notdef, 1593 units of 2048 - Chrome sets the cluster 15.5625
    // pixels wide -, the mark on it taking no room.
    try testing.expectEqual(@as(i32, 996), try length64(&rig, font, "\u{561}\u{302}"));
    try testing.expectEqual(@as(i32, 996), try length64(&rig, font, "\u{531}\u{302}"));
    // The marker as Chrome 159 sets it inside: 25.5625 pixels.
    try testing.expectEqual(@as(i32, 1636), try length64(&rig, font, "\u{561}\u{302}. "));
    // A letter and its mark that the font has are its own as before.
    try testing.expectEqual(@as(i32, 640), try length64(&rig, font, "x\u{302}"));
}
