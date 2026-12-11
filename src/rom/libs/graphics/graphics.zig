// SPDX-License-Identifier: MPL-2.0
//! graphics.library: the layer that draws.
//!
//! It has the display and the RastPort, and no drawing call yet. A caller
//! opens it and asks for a RastPort; with no tags it gets one on the
//! display, and it never touches rtg.library to do so, because this
//! library opens rtg itself.
//!
//! What it will draw into is rtg.library's: a board's display memory,
//! handed out as `RtgBitMap`s and put on the glass with RefreshRect.
//! rtg.library deliberately holds no drawing at all - a board offers what
//! its own engine can do and answers RTGERR_NOT_SUPPORTED for the rest -
//! and this is the layer that knows how, in software, when the board does
//! not.
//!
//! Each call is a file of its own in the folder for its category -
//! rastport/, draw/, bitmap/, blit/, text/, area/, region/ and errors/ -
//! and rows/ holds the row moves and fills they all come down to; the ROM
//! fonts are fonts/. The jump table is graphics_lvo.zig, the ROM tag and
//! init graphics_init.zig, the base graphics_base.zig. This file holds the
//! names the rest of the kernel reaches the library by, and the tests of
//! calls working together. Its functions are `sdk/fd/graphics_lib.fd` and
//! its types `sdk/libs/graphics/`.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;

/// graphics.library's base (graphics_base.zig).
const graphics_base = @import("graphics_base.zig");
/// graphics.library's ROM tag and init routine (graphics_init.zig).
const graphics_init = @import("graphics_init.zig");

// The tag is an export in .resident, found there by its address; this
// keeps it in whatever is built from graphics.library.
comptime {
    _ = &graphics_init.graphics_library_tag;
}

/// The library's base, for the modules that keep a pointer to it.
pub const GraphicsBase = graphics_base.GraphicsBase;
/// What the library is on exec's list as.
pub const LIBRARY_NAME = graphics_init.LIBRARY_NAME;
/// The ROM tag, for the host tests that make the library from it.
pub const graphics_library_tag = graphics_init.graphics_library_tag;

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;
/// The library's interface as the SDK has it, for the tests' calls.
const interface = sdk.interface.graphics;
const rastport = @import("rastport/_rastport.zig");
const fonts = @import("text/_text.zig");
const kept_glyphs = @import("text/_kept.zig");
const kept_lines = @import("text/_lines.zig");
const drawing = @import("draw/_draw.zig");
const rom_fonts = @import("fonts/_fonts.zig");
const regions = @import("region/_region.zig");
const LIBRARY_VERSION = graphics_init.LIBRARY_VERSION;
const LIBRARY_REVISION = graphics_init.LIBRARY_REVISION;

/// The kernel's exec, and the two libraries this one opens, to stand the
/// whole stack up around it.
const kexec = @import("../exec/exec.zig");
const kutility = @import("../utility/utility.zig");
const kunicode = @import("../unicode/unicode.zig");
const krtg = @import("../rtg/rtg.zig");
const fake = @import("../rtg_driver/fakeboard/fakeboard.zig");

/// exec on its test RAM, then utility, unicode, rtg and graphics from
/// their tags - the cold-start order, which is the order the init needs
/// them in.
fn setUp() !*GraphicsBase {
    try kexec.setUp();
    _ = try kunicode.makeForTests();
    _ = kexec.InitResident(kexec.SysBase, &kutility.utility_library_tag, null) orelse return error.NoUtility;
    _ = kexec.InitResident(kexec.SysBase, &krtg.rtg_library_tag, null) orelse return error.NoRtg;
    const made = kexec.InitResident(kexec.SysBase, &graphics_library_tag, null) orelse return error.NoGraphics;
    return @fieldParentPtr("lib", @as(*exec.Library, @ptrCast(@alignCast(made))));
}

/// The library through the SDK's interface, the way a caller reaches it.
fn base(gb: *GraphicsBase) *interface.GraphicsBase {
    return @ptrCast(gb);
}

fn kernelRtg(gb: *GraphicsBase) *krtg.RtgBase {
    return @ptrCast(@alignCast(gb.rtg_base));
}

/// No library here expunges itself, so the test gives back every open and
/// frees all three: graphics closes rtg and utility, rtg closes utility.
fn tearDown(gb: *GraphicsBase) !void {
    const rb = kernelRtg(gb);
    const ub: *kutility.UtilityBase = @ptrCast(@alignCast(gb.utility_base));

    // The pool outlives the library on a real machine, since nothing
    // expunges graphics.library; here it has to go back.
    freeOwnedForTests(gb);
    kexec.CloseLibrary(kexec.SysBase, &rb.lib);
    kexec.CloseLibrary(kexec.SysBase, &ub.lib);
    kexec.Remove(kexec.SysBase, &gb.lib.node);
    kexec.freeLibraryMemory(kexec.SysBase, &gb.lib);

    kexec.CloseLibrary(kexec.SysBase, &ub.lib);
    kexec.Remove(kexec.SysBase, &rb.lib.node);
    kexec.freeLibraryMemory(kexec.SysBase, &rb.lib);

    kutility.freeForTests(ub);
    try kexec.expectNoLeaks();
}

/// What the library owns and never gives back, since it never expunges -
/// its region pool, its copy of the ROM fonts and its open of
/// unicode.library - given back for a host test that takes it down, this
/// one's and those of the libraries built on it.
pub fn freeOwnedForTests(gb: *GraphicsBase) void {
    gb.sys_base.DeletePool(gb.region_pool);
    gb.sys_base.FreeVec(gb.rom_fonts);
    gb.sys_base.CloseLibrary(@ptrCast(@alignCast(gb.unicode_base)));
}

/// A surface over memory of the test's own, which no board is behind.
fn memorySurface(pixels: []u8, format: rtg.bitmaps.PixelFormat) rtg.Surface {
    return sizedSurface(pixels, format, 8, 4);
}

/// The same for a test that needs room: a shape with corners does not fit
/// in eight pixels by four.
fn sizedSurface(pixels: []u8, format: rtg.bitmaps.PixelFormat, width: u32, height: u32) rtg.Surface {
    const bytes = @max(rastport.formatBits(format) / 8, 1);
    return .{
        .pixels = pixels.ptr,
        .width = width,
        .height = height,
        .pitch = width * bytes,
        .size_bytes = pixels.len,
        .format = format,
    };
}

test {
    _ = graphics_base;
    _ = graphics_init;
    _ = @import("graphics_lvo.zig");
    _ = @import("area/_area.zig");
    _ = @import("area/areaarc.zig");
    _ = @import("area/areacircle.zig");
    _ = @import("area/areadraw.zig");
    _ = @import("area/areaellipse.zig");
    _ = @import("area/areaend.zig");
    _ = @import("area/areamove.zig");
    _ = @import("area/initarea.zig");
    _ = @import("bitmap/_bitmap.zig");
    _ = @import("bitmap/allocbitmaptaglist.zig");
    _ = @import("bitmap/freebitmap.zig");
    _ = @import("rows/_bands.zig");
    _ = @import("blit/_move.zig");
    _ = @import("blit/_lay.zig");
    _ = @import("blit/_scale.zig");
    _ = @import("blit/bltbitmaprects.zig");
    _ = @import("blit/blendbitmappixels.zig");
    _ = @import("blit/blendbitmaprect.zig");
    _ = @import("blit/tilepixelarray.zig");
    _ = @import("blit/_blit.zig");
    _ = @import("blit/bitmapscale.zig");
    _ = @import("blit/bltbitmap.zig");
    _ = @import("blit/bltbitmaprastport.zig");
    _ = @import("blit/bltmaskbitmaprastport.zig");
    _ = @import("blit/bltmaskrastport.zig");
    _ = @import("blit/bltpattern.zig");
    _ = @import("blit/bltrastport.zig");
    _ = @import("blit/blttemplate.zig");
    _ = @import("blit/writepixelarray.zig");
    _ = @import("blit/writelutpixelarray.zig");
    _ = @import("blit/writeyuvpixelarray.zig");
    _ = @import("blit/scaleyuvpixelarray.zig");
    _ = @import("blit/_yuv.zig");
    _ = @import("blit/scrollraster.zig");
    _ = @import("display/_display.zig");
    _ = @import("draw/_draw.zig");
    _ = @import("draw/draw.zig");
    _ = @import("draw/drawarc.zig");
    _ = @import("draw/drawcircle.zig");
    _ = @import("draw/drawellipse.zig");
    _ = @import("draw/drawhline.zig");
    _ = @import("draw/drawpoly.zig");
    _ = @import("draw/drawrect.zig");
    _ = @import("draw/drawvline.zig");
    _ = @import("draw/move.zig");
    _ = @import("draw/readpixel.zig");
    _ = @import("draw/rectfill.zig");
    _ = @import("draw/writepixel.zig");
    _ = @import("errors/graphicserrortext.zig");
    _ = @import("fonts/pospaz16.zig");
    _ = @import("fonts/pospaz8.zig");
    _ = @import("rastport/_rastport.zig");
    _ = @import("rastport/createrastporttaglist.zig");
    _ = @import("rastport/eraserect.zig");
    _ = @import("rastport/freerastport.zig");
    _ = @import("rastport/getrpattrs.zig");
    _ = @import("rastport/setrpattrs.zig");
    _ = @import("region/_region.zig");
    _ = @import("region/andrectregion.zig");
    _ = @import("region/andregionregion.zig");
    _ = @import("region/clearrectregion.zig");
    _ = @import("region/clearregion.zig");
    _ = @import("region/disposeregion.zig");
    _ = @import("region/newregion.zig");
    _ = @import("region/offsetregion.zig");
    _ = @import("region/orrectregion.zig");
    _ = @import("region/orregionregion.zig");
    _ = @import("region/pointinregion.zig");
    _ = @import("region/regionrectangles.zig");
    _ = @import("region/subregionregion.zig");
    _ = @import("region/xorrectregion.zig");
    _ = @import("region/xorregionregion.zig");
    _ = @import("rows/_rows.zig");
    _ = @import("text/_column.zig");
    _ = @import("text/_text.zig");
    _ = @import("text/addfont.zig");
    _ = @import("text/asksoftstyle.zig");
    _ = @import("text/closefont.zig");
    _ = @import("text/fontextent.zig");
    _ = @import("text/openfont.zig");
    _ = @import("text/remfont.zig");
    _ = @import("text/setsoftstyle.zig");
    _ = @import("text/text.zig");
    _ = @import("text/textextent.zig");
    _ = @import("text/textfit.zig");
    _ = @import("text/textlength.zig");
}

test "graphics.library: made from its tag, opened by name, and it stays" {
    const gb = try setUp();
    defer kexec.deinit();

    try testing.expectEqualStrings(LIBRARY_NAME, gb.lib.name());
    try testing.expectEqual(@as(u16, LIBRARY_VERSION), gb.lib.version);
    try testing.expectEqual(@as(u16, LIBRARY_REVISION), gb.lib.revision);
    try testing.expectEqual(kexec.SysBase, @as(*kexec.ExecBase, @ptrCast(@alignCast(gb.sys_base))));

    // The init opened both, and found no display: nothing has made a board.
    try testing.expect(gb.view == null);
    try testing.expectEqualStrings(kutility.LIBRARY_NAME, @as(*kutility.UtilityBase, @ptrCast(@alignCast(gb.utility_base))).lib.name());
    try testing.expectEqualStrings(krtg.LIBRARY_NAME, kernelRtg(gb).lib.name());

    // Open and close through the list, as a program does.
    try testing.expectEqual(&gb.lib, kexec.OpenLibrary(kexec.SysBase, LIBRARY_NAME, LIBRARY_VERSION).?);
    try testing.expectEqual(@as(u16, 1), gb.lib.open_cnt);
    kexec.CloseLibrary(kexec.SysBase, &gb.lib);
    try testing.expectEqual(@as(u16, 0), gb.lib.open_cnt);

    // A closed ROM library is not expunged: the close leaves it on the
    // list, and an expunge of its own accord frees nothing.
    try testing.expect(graphics_base.expunge(&gb.lib) == null);
    try testing.expectEqual(&gb.lib.node, kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, LIBRARY_NAME).?);

    // A version past this one is refused.
    try testing.expect(kexec.OpenLibrary(kexec.SysBase, LIBRARY_NAME, LIBRARY_VERSION + 1) == null);

    try tearDown(gb);
}

test "a pen is a colour, packed once into the surface's format" {
    const red = graphics.penRGB(0xFF, 0x00, 0x00);
    try testing.expectEqual(@as(u32, 0xFFFF_0000), red);
    try testing.expect(graphics.penIsOpaque(red));
    try testing.expect(!graphics.penIsOpaque(graphics.penARGB(0x80, 0xFF, 0, 0)));

    // A 0xAARRGGBB word written to memory here is b, g, r, a.
    try testing.expectEqual(@as(?u32, 0xFFFF_0000), rastport.packPen(.bgra32, red));
    try testing.expectEqual(@as(?u32, 0xFF00_00FF), rastport.packPen(.rgba32, red));
    try testing.expectEqual(@as(?u32, 0xF800), rastport.packPen(.rgb565, red));
    try testing.expectEqual(@as(?u32, 0xFC00), rastport.packPen(.argb1555, red));
    try testing.expectEqual(@as(?u32, 0x7C00), rastport.packPen(.argb1555, graphics.penARGB(0, 0xFF, 0, 0)));
    try testing.expectEqual(@as(?u32, 0xFF_0000), rastport.packPen(.bgr24, red));
    try testing.expectEqual(@as(?u32, 0xFF), rastport.packPen(.rgb24, red));

    // Green and blue land where the format says, not where the pen has them.
    try testing.expectEqual(@as(?u32, 0x07E0), rastport.packPen(.rgb565, graphics.penRGB(0, 0xFF, 0)));
    try testing.expectEqual(@as(?u32, 0x001F), rastport.packPen(.rgb565, graphics.penRGB(0, 0, 0xFF)));

    // Two formats have no mapping until something decides one.
    try testing.expect(rastport.packPen(.indexed8, red) == null);
    try testing.expect(rastport.packPen(.mono1, red) == null);

    // A coverage plane takes the pen's brightness, so drawing in white
    // builds a shape that covers fully and black one that covers not at
    // all - which is what BlurCoverage softens and
    // BltCoverBitMapRastPort reads.
    try testing.expectEqual(@as(?u32, 255), rastport.packPen(.gray8, graphics.penRGB(255, 255, 255)));
    try testing.expectEqual(@as(?u32, 0), rastport.packPen(.gray8, graphics.penRGB(0, 0, 0)));
    try testing.expectEqual(@as(graphics.Pen, 0xFF80_8080), rastport.unpackPen(.gray8, 0x80));
}

test "a RastPort on plain memory: no board behind it, and it comes back" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const tag_list = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{},
    };

    const rp = base(gb).CreateRastPortTagList(&tag_list) orelse return error.NoRastPort;
    const port: *rastport.RastPort = @ptrCast(@alignCast(rp));
    try testing.expectEqual(&surface, port.surface);
    // Plain memory, so there is no board and every operation is software.
    try testing.expect(port.bitmap == null);
    // White on black by default, packed for rgb565.
    try testing.expectEqual(@as(u32, 0xFFFF_FFFF), port.fg_pen);
    try testing.expectEqual(@as(u32, 0xFF00_0000), port.bg_pen);
    try testing.expectEqual(@as(u32, 0xFFFF), port.fg_packed);
    try testing.expectEqual(@as(u32, 0x0000), port.bg_packed);
    try testing.expectEqual(graphics.DRMD_JAM1, port.draw_mode);
    try testing.expectEqual(@as(i32, 0), port.cp_x);

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

test "the tags set the state at birth" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [128]u8 = @splat(0);
    var surface = memorySurface(&pixels, .bgra32);
    const half_red = graphics.penARGB(0x80, 0xFF, 0x00, 0x00);
    const tag_list = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = half_red },
        .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(0, 0, 0xFF) },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_BLEND },
        .{},
    };

    const rp = base(gb).CreateRastPortTagList(&tag_list) orelse return error.NoRastPort;
    const port: *rastport.RastPort = @ptrCast(@alignCast(rp));
    try testing.expectEqual(half_red, port.fg_pen);
    // Not opaque, so it can never be handed to a board's engine.
    try testing.expect(!graphics.penIsOpaque(port.fg_pen));
    try testing.expectEqual(half_red, port.fg_packed);
    try testing.expectEqual(graphics.DRMD_BLEND, port.draw_mode);

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

test "a format with no pen mapping is refused, not handed back to fail later" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [32]u8 = @splat(0);
    var surface = memorySurface(&pixels, .indexed8);
    const tag_list = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{},
    };
    try testing.expect(base(gb).CreateRastPortTagList(&tag_list) == null);

    try tearDown(gb);
}

test "no display and no buffer named: no RastPort, and it is not a crash" {
    const gb = try setUp();
    defer kexec.deinit();

    try testing.expect(base(gb).CreateRastPortTagList(null) == null);
    try testing.expect(gb.view == null);
    // Null is allowed and does nothing.
    base(gb).FreeRastPort(null);

    try tearDown(gb);
}

test "with a display: no tags finds the View, and the buffer it is showing" {
    const gb = try setUp();
    defer kexec.deinit();

    const rb = kernelRtg(gb);
    const rbi: *sdk.interface.rtg.RtgBase = @ptrCast(rb);
    const state = fake.add(rb.sys_base, rbi) orelse return error.NoDriver;

    const board = fake.makeDisplay(state, 8, 4, .rgb565) orelse return error.NoBoard;
    const bm = rbi.AllocBitMap(
        board,
        8,
        4,
        @intFromEnum(rtg.bitmaps.PixelFormat.rgb565),
        rtg.bitmaps.RTGBMF_DISPLAYABLE,
    ) orelse return error.NoBitMap;
    try testing.expectEqual(rtg.errors.RTGERR_OK, rbi.ShowBitMap(board, bm));

    // No tags at all: the first board rtg lists, and what it is showing.
    const rp = base(gb).CreateRastPortTagList(null) orelse return error.NoRastPort;
    const port: *rastport.RastPort = @ptrCast(@alignCast(rp));
    try testing.expectEqual(board, gb.view.?);
    try testing.expectEqual(bm, port.bitmap.?);
    // The board's buffer arrives as a surface by pointer: same address.
    try testing.expectEqual(@intFromPtr(bm), @intFromPtr(port.surface));

    // Naming the board reaches the same buffer.
    const by_board = [_]TagItem{
        .{ .tag = graphics.RPTAG_Board, .data = @intFromPtr(board) },
        .{},
    };
    const rp2 = base(gb).CreateRastPortTagList(&by_board) orelse return error.NoRastPort;
    try testing.expectEqual(bm, @as(*rastport.RastPort, @ptrCast(@alignCast(rp2))).bitmap.?);

    base(gb).FreeRastPort(rp);
    base(gb).FreeRastPort(rp2);
    rbi.FreeBitMap(bm);
    _ = fake.remove(state);
    try tearDown(gb);
}

/// A RastPort on a memory surface of the test's own, so the software path
/// can be looked at pixel by pixel.
fn onMemory(gb: *GraphicsBase, surface: *rtg.Surface, extra: ?[*]const TagItem) !*rastport.RastPort {
    var tag_list = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(surface) },
        .{ .tag = sdk.utility.TAG_MORE, .data = 0 },
    };
    tag_list[1] = if (extra) |more|
        .{ .tag = sdk.utility.TAG_MORE, .data = @intFromPtr(more) }
    else
        .{};
    const rp = base(gb).CreateRastPortTagList(&tag_list) orelse return error.NoRastPort;
    return @ptrCast(@alignCast(rp));
}

/// The pixel at (x, y) of an rgb565 surface, read a byte at a time as the
/// library writes it - a surface's rows are aligned to nothing in
/// particular, and a buffer of test bytes to less than that.
fn pixelAt(surface: *const rtg.Surface, x: u32, y: u32) u16 {
    const at = surface.pixels.? + @as(usize, y) * surface.pitch + x * 2;
    return @as(u16, at[0]) | @as(u16, at[1]) << 8;
}

test "FillRoundRect: the corners are taken off and the middle is whole" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [16 * 16 * 2]u8 = @splat(0);
    var surface = sizedSurface(&pixels, .rgb565, 16, 16);
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const rp = try onMemory(gb, &surface, &red);

    base(gb).FillRoundRect(@ptrCast(rp), &.{ .max_x = 16, .max_y = 16 }, 4);

    // The corner pixel is outside the shape and the one on the diagonal
    // inside it; the middle of every edge is filled.
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 15, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 0, 15));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 8, 0));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 0, 8));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 8, 8));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 15, 8));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "FillRoundRect: radius 0 is the rectangle, and a huge radius is a disc" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [16 * 16 * 2]u8 = @splat(0);
    var surface = sizedSurface(&pixels, .rgb565, 16, 16);
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const rp = try onMemory(gb, &surface, &red);

    base(gb).FillRoundRect(@ptrCast(rp), &.{ .max_x = 8, .max_y = 8 }, 0);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 7, 7));

    // Taken down to half the shorter side: the corners go, the middle
    // stays, and nothing is written outside the rectangle.
    base(gb).FillRoundRect(@ptrCast(rp), &.{ .min_y = 8, .max_x = 8, .max_y = 16 }, 999);
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 0, 8));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 4, 8));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 8, 12));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "DrawRoundRect: an outline round a fill of the same shape leaves no gap" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [16 * 16 * 2]u8 = @splat(0);
    var surface = sizedSurface(&pixels, .rgb565, 16, 16);
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const rp = try onMemory(gb, &surface, &red);
    const box = graphics.Rect{ .max_x = 16, .max_y = 16 };

    base(gb).FillRoundRect(@ptrCast(rp), &box, 5);
    // Every pixel the outline writes is one the fill had already written,
    // so the two agree on where the shape's edge is.
    var before: [16 * 16 * 2]u8 = undefined;
    @memcpy(&before, &pixels);
    base(gb).DrawRoundRect(@ptrCast(rp), &box, 5);
    try testing.expectEqualSlices(u8, &before, &pixels);

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "DrawRoundBevel: light on the top and left, dark on the bottom and right, meeting on the diagonals" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [40 * 16 * 2]u8 = @splat(0);
    var surface = sizedSurface(&pixels, .rgb565, 40, 16);
    const blue = graphics.penRGB(0, 0, 255);
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = blue },
        .{ .tag = graphics.RPTAG_LineWidth, .data = 2 },
        .{},
    };
    const rp = try onMemory(gb, &surface, &tags);
    const light = graphics.penRGB(255, 255, 255);
    const dark = graphics.penRGB(255, 0, 0);
    const box = graphics.Rect{ .max_x = 40, .max_y = 16 };
    base(gb).DrawRoundBevel(@ptrCast(rp), &box, 6, light, dark);

    const white: u16 = 0xFFFF;
    const red: u16 = 0xF800;
    // The straight runs: top and left light, bottom and right dark, two
    // pixels deep, the inside untouched.
    try testing.expectEqual(white, pixelAt(&surface, 20, 0));
    try testing.expectEqual(white, pixelAt(&surface, 20, 1));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 20, 2));
    try testing.expectEqual(white, pixelAt(&surface, 0, 8));
    try testing.expectEqual(red, pixelAt(&surface, 20, 15));
    try testing.expectEqual(red, pixelAt(&surface, 39, 8));
    // The top-right corner: light above its diagonal, dark to the right
    // of it; the bottom-left the same way round.
    try testing.expectEqual(white, pixelAt(&surface, 34, 0));
    try testing.expectEqual(red, pixelAt(&surface, 39, 5));
    try testing.expectEqual(white, pixelAt(&surface, 0, 10));
    try testing.expectEqual(red, pixelAt(&surface, 5, 15));
    // On a box this wide the change is in the corners, not in the middle
    // of the long edges.
    try testing.expectEqual(white, pixelAt(&surface, 30, 0));
    try testing.expectEqual(red, pixelAt(&surface, 10, 15));
    // The pen as it was.
    var pen: graphics.Pen = 0;
    base(gb).GetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&pen) }, .{} });
    try testing.expectEqual(blue, pen);

    // Smooth: the same two sides, and every pixel one colour or the other
    // or the ground - the change between them is hard.
    @memset(&pixels, 0);
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = 1 }, .{} });
    base(gb).DrawRoundBevel(@ptrCast(rp), &box, 6, light, dark);
    try testing.expectEqual(white, pixelAt(&surface, 20, 0));
    try testing.expectEqual(red, pixelAt(&surface, 20, 15));
    try testing.expectEqual(red, pixelAt(&surface, 39, 8));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "FillArc: a whole turn is a disc, a sweep is a wedge, and none is nothing" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [32 * 32 * 2]u8 = @splat(0);
    var surface = sizedSurface(&pixels, .rgb565, 32, 32);
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const rp = try onMemory(gb, &surface, &red);

    base(gb).FillArc(@ptrCast(rp), &.{ .cx = 16, .cy = 16, .radius = 10 });
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 16, 16));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 16, 7));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 16, 4));

    // A ring: the middle is left alone.
    @memset(&pixels, 0);
    base(gb).FillArc(@ptrCast(rp), &.{ .cx = 16, .cy = 16, .radius = 10, .inner = 6 });
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 16, 16));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 16, 8));

    // A quarter, from 0 degrees to 90: to the right and up the screen.
    @memset(&pixels, 0);
    base(gb).FillArc(@ptrCast(rp), &.{ .cx = 16, .cy = 16, .radius = 10, .from = 0, .to = 90 });
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 20, 12));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 12, 20));

    // No sweep at all.
    @memset(&pixels, 0);
    base(gb).FillArc(@ptrCast(rp), &.{ .cx = 16, .cy = 16, .radius = 10, .from = 45, .to = 45 });
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 16, 16));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "BltCoverBitMapRastPort: none of it, half of it, all of it" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const rp = try onMemory(gb, &surface, &[_]TagItem{.{}});

    // A source of solid white, the destination black.
    var src_pixels: [8 * 4 * 2]u8 = @splat(0xFF);
    var src = memorySurface(&src_pixels, .rgb565);
    const whole = graphics.Rect{ .max_x = 8, .max_y = 4 };

    base(gb).BltCoverBitMapRastPort(&src, &whole, @ptrCast(rp), 0, 0, &.{ .alpha = 0 });
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 1, 1));

    base(gb).BltCoverBitMapRastPort(&src, &whole, @ptrCast(rp), 0, 0, &.{ .alpha = 255 });
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 1, 1));

    // Half of white over black is grey, and grey in rgb565 is neither 0
    // nor 0xFFFF.
    @memset(&pixels, 0);
    base(gb).BltCoverBitMapRastPort(&src, &whole, @ptrCast(rp), 0, 0, &.{ .alpha = 128 });
    const half = pixelAt(&surface, 1, 1);
    try testing.expect(half != 0 and half != 0xFFFF);

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "BltCoverBitMapRastPort: a coverage plane travels with the shape" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const rp = try onMemory(gb, &surface, &[_]TagItem{.{}});
    var src_pixels: [8 * 4 * 2]u8 = @splat(0xFF);
    var src = memorySurface(&src_pixels, .rgb565);

    // A plane that covers the left half of the rectangle and not the
    // right, read at the source rectangle's own corner.
    var plane: [8 * 4]u8 = @splat(0);
    for (0..4) |y| for (0..4) |x| {
        plane[y * 8 + x] = 255;
    };

    base(gb).BltCoverBitMapRastPort(&src, &.{ .max_x = 8, .max_y = 4 }, @ptrCast(rp), 0, 0, &.{
        .bits = &plane,
        .pitch = 8,
    });
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 1, 1));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 6, 1));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "a coverage plane takes drawing and pictures, and reads back as grey" {
    const gb = try setUp();
    defer kexec.deinit();

    // A RastPort on a gray8 surface: what used to be refused.
    var plane: [8 * 4]u8 = @splat(0);
    var cover = memorySurface(&plane, .gray8);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const on_cover = try onMemory(gb, &cover, &white);
    base(gb).RectFill(@ptrCast(on_cover), &.{ .max_x = 4, .max_y = 4 });
    try testing.expectEqual(@as(u8, 255), plane[0]);
    try testing.expectEqual(@as(u8, 0), plane[5]);

    // The plane put on a display surface as a picture comes out as the
    // grey it stands for.
    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const rp = try onMemory(gb, &surface, &[_]TagItem{.{}});
    base(gb).WritePixelArray(@ptrCast(rp), &plane, 8, @intFromEnum(rtg.bitmaps.PixelFormat.gray8), 0, 0, &.{ .max_x = 8, .max_y = 4 });
    try testing.expectEqual(graphics.GERR_OK, @as(i32, @intCast(rp.last_error)));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 1, 1));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 5, 1));

    base(gb).FreeRastPort(@ptrCast(rp));
    base(gb).FreeRastPort(@ptrCast(on_cover));
    try tearDown(gb);
}

test "BlurCoverage: a hard edge becomes a slope, and only gray8 is touched" {
    const gb = try setUp();
    defer kexec.deinit();

    // Three passes of radius 3 reach nine pixels, so a pixel keeps full
    // coverage only where everything within nine of it was covered: the
    // surface has to be wider than the blur to show that at all.
    var pixels: [48 * 32]u8 = @splat(0);
    var surface = sizedSurface(&pixels, .gray8, 48, 32);
    for (0..32) |y| for (0..24) |x| {
        pixels[y * 48 + x] = 255;
    };
    base(gb).BlurCoverage(&surface, &.{ .max_x = 48, .max_y = 32 }, 3);

    const middle = 16 * 48;
    try testing.expectEqual(@as(u8, 255), pixels[middle + 12]);
    try testing.expectEqual(@as(u8, 0), pixels[middle + 46]);
    // The edge is now a slope rather than a step.
    try testing.expect(pixels[middle + 22] > pixels[middle + 26]);
    try testing.expect(pixels[middle + 26] > 0);
    // What the area's own edge cuts off fades too, because outside it
    // reads as nothing.
    try testing.expect(pixels[12] < 255);

    // Another format is left exactly as it was.
    var other: [8 * 4 * 2]u8 = @splat(0x5A);
    var rgb = memorySurface(&other, .rgb565);
    base(gb).BlurCoverage(&rgb, &.{ .max_x = 8, .max_y = 4 }, 2);
    for (other) |byte| try testing.expectEqual(@as(u8, 0x5A), byte);

    try tearDown(gb);
}

test "RPTAG_FillStyle: a gradient down a rectangle, kept as a copy, and lines keep the pen" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const rp = try onMemory(gb, &surface, &red);

    // Black at the top to white at the bottom, undithered so every pixel
    // of a row is the same.
    var fill = graphics.FillStyle{ .flags = graphics.FILLF_NODITHER };
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = @intFromPtr(&fill) }, .{} });
    // Changed after it was set: the RastPort's copy is what counts.
    fill.stops[0].pen = graphics.penRGB(0, 255, 0);
    var kept: usize = 0;
    base(gb).GetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = @intFromPtr(&kept) }, .{} });
    try testing.expect(kept != 0 and kept != @intFromPtr(&fill));
    try testing.expectEqual(@as(graphics.Pen, 0xFF00_0000), @as(*const graphics.FillStyle, @ptrFromInt(kept)).stops[0].pen);

    base(gb).RectFill(@ptrCast(rp), &.{ .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 0, 0));
    try testing.expectEqual(pixelAt(&surface, 0, 2), pixelAt(&surface, 7, 2));
    try testing.expect(pixelAt(&surface, 0, 3) > pixelAt(&surface, 0, 1));
    try testing.expect(pixelAt(&surface, 0, 1) != 0);

    // A line is not a fill: it keeps the pen.
    base(gb).DrawHLine(@ptrCast(rp), 0, 0, 8);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 3, 0));

    // 0 is the pen again.
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = 0 }, .{} });
    base(gb).RectFill(@ptrCast(rp), &.{ .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 4, 3));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "RPTAG_FillStyle: radial from a centre, a tile anchored to the RastPort, and dithering on 16 bits" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [16 * 16 * 2]u8 = @splat(0);
    var surface = sizedSurface(&pixels, .rgb565, 16, 16);
    const rp = try onMemory(gb, &surface, &[_]TagItem{.{}});
    const half = graphics.FILL_ONE / 2;

    // White at the centre, black at the edge: a disc filled from its middle.
    const ring = graphics.FillStyle{
        .kind = graphics.FILL_RADIAL,
        .flags = graphics.FILLF_NODITHER,
        .from_x = half,
        .from_y = half,
        .to_x = graphics.FILL_ONE,
        .to_y = half,
        .stops = .{ .{ .at = 0, .pen = 0xFFFF_FFFF }, .{ .at = graphics.FILL_ONE, .pen = 0xFF00_0000 }, .{}, .{} },
    };
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = @intFromPtr(&ring) }, .{} });
    base(gb).FillArc(@ptrCast(rp), &.{ .cx = 8, .cy = 8, .radius = 7 });
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 8, 8));
    try testing.expect(pixelAt(&surface, 8, 8) > pixelAt(&surface, 8, 3));

    // A tile of two pixels, red and blue, repeated along a row.
    var tile_pixels = [_]u16{ 0xF800, 0x001F };
    const tile = rtg.Surface{ .pixels = @ptrCast(&tile_pixels), .width = 2, .height = 1, .pitch = 4, .size_bytes = 4, .format = .rgb565 };
    const tiled = graphics.FillStyle{ .kind = graphics.FILL_TILE, .tile = &tile };
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = @intFromPtr(&tiled) }, .{} });
    base(gb).RectFill(@ptrCast(rp), &.{ .min_x = 1, .max_x = 6, .max_y = 1 });
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 1, 0));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 2, 0));
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 3, 0));

    // A gradient whose colours lie between two of rgb565's steps: flat
    // undithered, a pattern dithered.
    const narrow = [2]graphics.GradientStop{ .{ .at = 0, .pen = 0xFF44_4444 }, .{ .at = graphics.FILL_ONE, .pen = 0xFF44_4444 } };
    var flat = graphics.FillStyle{ .flags = graphics.FILLF_NODITHER };
    flat.stops[0] = narrow[0];
    flat.stops[1] = narrow[1];
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = @intFromPtr(&flat) }, .{} });
    base(gb).RectFill(@ptrCast(rp), &.{ .min_y = 4, .max_x = 16, .max_y = 8 });
    var differs = false;
    for (0..16) |x| {
        if (pixelAt(&surface, @intCast(x), 5) != pixelAt(&surface, 0, 5)) differs = true;
    }
    try testing.expect(!differs);
    var smooth = flat;
    smooth.flags = 0;
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = @intFromPtr(&smooth) }, .{} });
    base(gb).RectFill(@ptrCast(rp), &.{ .min_y = 4, .max_x = 16, .max_y = 8 });
    for (0..16) |x| {
        if (pixelAt(&surface, @intCast(x), 5) != pixelAt(&surface, 0, 5)) differs = true;
    }
    try testing.expect(differs);

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "RPTAG_FillStyle dithered on 16 bits: a colour the surface holds comes out as it is, others average to themselves as shown" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [4 * 4 * 2]u8 = @splat(0);
    var surface = sizedSurface(&pixels, .rgb565, 4, 4);
    const rp = try onMemory(gb, &surface, &[_]TagItem{.{}});
    var style = graphics.FillStyle{};

    // Every step of each channel, widened as a display widens it: the
    // same value in all sixteen pixels.
    for (0..64) |step| {
        const value: u16 = @intCast((step & 31) << 11 | step << 5 | (31 - (step & 31)));
        const pen = rastport.unpackPen(.rgb565, value);
        style.stops[0].pen = pen;
        style.stops[1].pen = pen;
        base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = @intFromPtr(&style) }, .{} });
        base(gb).RectFill(@ptrCast(rp), &.{ .max_x = 4, .max_y = 4 });
        for (0..16) |i| try testing.expectEqual(value, pixelAt(&surface, @intCast(i % 4), @intCast(i / 4)));
    }

    // Colours between the steps: each channel of the four by four, widened,
    // averages to the colour's to within one of 255.
    for ([_]u32{ 0xFF44_7A2D, 0xFF0B_F3C1, 0xFF80_8080, 0xFFFE_0103, 0xFF01_02FD }) |pen| {
        style.stops[0].pen = pen;
        style.stops[1].pen = pen;
        base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = @intFromPtr(&style) }, .{} });
        base(gb).RectFill(@ptrCast(rp), &.{ .max_x = 4, .max_y = 4 });
        var sums: [3]i64 = @splat(0);
        for (0..16) |i| {
            const shown = rastport.unpackPen(.rgb565, pixelAt(&surface, @intCast(i % 4), @intCast(i / 4)));
            for (&sums, 0..) |*sum, channel| sum.* += shown >> @intCast(16 - 8 * channel) & 0xFF;
        }
        for (sums, 0..) |sum, channel| {
            const wanted: i64 = pen >> @intCast(16 - 8 * channel) & 0xFF;
            try testing.expect(@abs(sum - wanted * 16) <= 16);
        }
    }

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "RPTAG_LineWidth: an outline grows inward, a ring has no gaps, a line is a brush" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [16 * 16 * 2]u8 = @splat(0);
    var surface = sizedSurface(&pixels, .rgb565, 16, 16);
    const red = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) },
        .{ .tag = graphics.RPTAG_LineWidth, .data = 3 },
        .{},
    };
    const rp = try onMemory(gb, &surface, &red);
    var width: u32 = 0;
    base(gb).GetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_LineWidth, .data = @intFromPtr(&width) }, .{} });
    try testing.expectEqual(@as(u32, 3), width);

    // Three deep on every side of the box, inside it, and nothing outside.
    base(gb).DrawRect(@ptrCast(rp), &.{ .min_x = 2, .min_y = 2, .max_x = 14, .max_y = 14 });
    for ([_]u32{ 2, 3, 4 }) |x| try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, x, 8));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 5, 8));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 1, 8));
    for ([_]u32{ 11, 12, 13 }) |x| try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, x, 8));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 8, 4));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 8, 5));

    // A circle's ring: on every row it crosses, the ring is unbroken from
    // its outer edge in - no pixel missing between the two edges of it.
    @memset(&pixels, 0);
    base(gb).DrawCircle(@ptrCast(rp), 8, 8, 6);
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 8, 8));
    for (2..15) |row| {
        var x: u32 = 0;
        while (x < 16 and pixelAt(&surface, x, @intCast(row)) == 0) x += 1;
        if (x == 16) continue;
        var run: u32 = 0;
        while (x < 16 and pixelAt(&surface, x, @intCast(row)) != 0) : (x += 1) run += 1;
        try testing.expect(run >= 1);
    }
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 2, 8));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 4, 8));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 5, 8));

    // A line three wide: three rows, square at its ends.
    @memset(&pixels, 0);
    base(gb).Move(@ptrCast(rp), 3, 8);
    base(gb).Draw(@ptrCast(rp), 12, 8);
    for ([_]u32{ 7, 8, 9 }) |y| try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 7, y));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 7, 6));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 2, 8));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 1, 8));

    // One is the least, and is every line's width as before.
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_LineWidth, .data = 0 }, .{} });
    base(gb).GetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_LineWidth, .data = @intFromPtr(&width) }, .{} });
    try testing.expectEqual(@as(u32, 1), width);
    @memset(&pixels, 0);
    base(gb).DrawRect(@ptrCast(rp), &.{ .min_x = 2, .min_y = 2, .max_x = 14, .max_y = 14 });
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 2, 8));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 3, 8));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "RPTAG_Smooth: a curve's edge lands part-way, a straight edge is exactly as hard" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [24 * 24 * 4]u8 = @splat(0);
    var surface = sizedSurface(&pixels, .bgra32, 24, 24);
    const white = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = graphics.RPTAG_Smooth, .data = 1 },
        .{},
    };
    const rp = try onMemory(gb, &surface, &white);
    const at = struct {
        fn grey(px: []const u8, x: usize, y: usize) u8 {
            return px[(y * 24 + x) * 4];
        }
    };

    // A disc: solid in the middle, nothing well outside, and somewhere on
    // its edge a pixel neither.
    base(gb).FillArc(@ptrCast(rp), &.{ .cx = 12, .cy = 12, .radius = 9 });
    try testing.expectEqual(@as(u8, 255), at.grey(&pixels, 12, 12));
    try testing.expectEqual(@as(u8, 0), at.grey(&pixels, 0, 0));
    var between = false;
    for (0..24) |x| {
        const g = at.grey(&pixels, x, 6);
        if (g != 0 and g != 255) between = true;
    }
    try testing.expect(between);

    // A rectangle has no curve: exactly the hard one.
    @memset(&pixels, 0);
    base(gb).RectFill(@ptrCast(rp), &.{ .min_x = 3, .min_y = 3, .max_x = 9, .max_y = 9 });
    try testing.expectEqual(@as(u8, 255), at.grey(&pixels, 3, 3));
    try testing.expectEqual(@as(u8, 0), at.grey(&pixels, 2, 3));
    try testing.expectEqual(@as(u8, 0), at.grey(&pixels, 9, 8));

    // A ring with a hole: solid on its band, nothing in the hole.
    @memset(&pixels, 0);
    base(gb).FillArc(@ptrCast(rp), &.{ .cx = 12, .cy = 12, .radius = 10, .inner = 5 });
    try testing.expectEqual(@as(u8, 0), at.grey(&pixels, 12, 12));
    try testing.expectEqual(@as(u8, 255), at.grey(&pixels, 4, 12));

    // A slanted line shares its ink between neighbours; a level one does
    // not need to.
    @memset(&pixels, 0);
    base(gb).Move(@ptrCast(rp), 2, 2);
    base(gb).Draw(@ptrCast(rp), 21, 9);
    var shared = false;
    for (0..24) |x| {
        for (0..24) |y| {
            const g = at.grey(&pixels, x, y);
            if (g != 0 and g != 255) shared = true;
        }
    }
    try testing.expect(shared);

    // Hard again: no pixel between.
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = 0 }, .{} });
    @memset(&pixels, 0);
    base(gb).FillArc(@ptrCast(rp), &.{ .cx = 12, .cy = 12, .radius = 9 });
    for (0..24) |x| {
        const g = at.grey(&pixels, x, 6);
        try testing.expect(g == 0 or g == 255);
    }

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "RPTAG_Smooth: a picture made larger is mixed between its pixels" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 4]u8 = @splat(0);
    var surface = memorySurface(&pixels, .bgra32);
    const rp = try onMemory(gb, &surface, &[_]TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = 1 }, .{} });

    // Black and white side by side, stretched across eight: the middle of
    // it is grey, the ends are what they were.
    const two = [2]u32{ 0xFF00_0000, 0xFFFF_FFFF };
    base(gb).ScalePixelArray(@ptrCast(rp), @ptrCast(&two), 8, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &.{ .max_x = 2, .max_y = 1 }, &.{ .max_x = 8, .max_y = 1 });
    try testing.expectEqual(@as(u8, 0), pixels[0]);
    try testing.expectEqual(@as(u8, 255), pixels[7 * 4]);
    const middle = pixels[4 * 4];
    try testing.expect(middle > 40 and middle < 215);

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "RPTAG_Smooth: a picture made smaller is the mean of all it covers" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 4]u8 = @splat(0);
    var surface = memorySurface(&pixels, .bgra32);
    const rp = try onMemory(gb, &surface, &[_]TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = 1 }, .{} });

    // Five greys into two: each takes two and a half of them, the middle
    // one half each - (0 + 100 + 200 / 2) / 2.5 and (200 / 2 + 40 + 80) / 2.5.
    var greys: [5]u32 = undefined;
    for (&greys, [_]u32{ 0, 100, 200, 40, 80 }) |*grey, level| grey.* = 0xFF00_0000 | level * 0x01_0101;
    base(gb).ScalePixelArray(@ptrCast(rp), @ptrCast(&greys), 5 * 4, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &.{ .max_x = 5, .max_y = 1 }, &.{ .max_x = 2, .max_y = 1 });
    try testing.expectEqual(@as(u8, 80), pixels[0]);
    try testing.expectEqual(@as(u8, 88), pixels[4]);
    try testing.expectEqual(@as(u8, 255), pixels[3]);

    // A checkerboard of eight by four into two by one, both ways smaller:
    // half of each sixteen white, 127.5 rounded up - where the nearest
    // pixel would be black or white.
    var board: [8 * 4 * 4]u8 = undefined;
    var checks = memorySurface(&board, .bgra32);
    for (0..4) |y| for (0..8) |x| {
        const white = (x + y) % 2 == 1;
        @memset(board[(y * 8 + x) * 4 ..][0..4], if (white) 255 else 0);
        board[(y * 8 + x) * 4 + 3] = 255;
    };
    base(gb).BitMapScale(&checks, &.{ .max_x = 8, .max_y = 4 }, @ptrCast(rp), &.{ .min_y = 2, .max_x = 2, .max_y = 3 });
    const row = 2 * 8 * 4;
    for ([_]usize{ 0, 4 }) |at| {
        try testing.expectEqual(@as(u8, 128), pixels[row + at]);
        try testing.expectEqual(@as(u8, 128), pixels[row + at + 2]);
    }

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "RectFill: half-open, so max is one past the last pixel" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const rp = try onMemory(gb, &surface, &red);

    base(gb).RectFill(@ptrCast(rp), &.{ .min_x = 1, .min_y = 1, .max_x = 3, .max_y = 3 });

    // Four pixels, and the row and column at max are not among them.
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 1, 1));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 2, 2));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 3, 3));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 0, 1));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 1, 0));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "RectFill: clipped to the surface, and a clip only ever narrows" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onMemory(gb, &surface, &white);

    // Reaching past every edge writes what is inside and nothing else.
    base(gb).RectFill(@ptrCast(rp), &.{ .min_x = -10, .min_y = -10, .max_x = 100, .max_y = 100 });
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 7, 3));

    // Entirely outside draws nothing, which is an answer and not an error.
    var clean: [8 * 4 * 2]u8 = @splat(0);
    var other = memorySurface(&clean, .rgb565);
    const rp2 = try onMemory(gb, &other, &white);
    base(gb).RectFill(@ptrCast(rp2), &.{ .min_x = 20, .min_y = 20, .max_x = 30, .max_y = 30 });
    for (clean) |byte| try testing.expectEqual(@as(u8, 0), byte);

    // A clip narrows; one bigger than the surface is clamped to it.
    var third: [8 * 4 * 2]u8 = @splat(0);
    var inside = memorySurface(&third, .rgb565);
    const clip = graphics.Rect{ .min_x = 2, .min_y = 1, .max_x = 4, .max_y = 2 };
    const clipped = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) },
        .{},
    };
    const rp3 = try onMemory(gb, &inside, &clipped);
    base(gb).RectFill(@ptrCast(rp3), &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&inside, 2, 1));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&inside, 3, 1));
    try testing.expectEqual(@as(u16, 0), pixelAt(&inside, 1, 1));
    try testing.expectEqual(@as(u16, 0), pixelAt(&inside, 2, 2));

    base(gb).FreeRastPort(@ptrCast(rp));
    base(gb).FreeRastPort(@ptrCast(rp2));
    base(gb).FreeRastPort(@ptrCast(rp3));
    try tearDown(gb);
}

/// A buffer of a board's, for the batch tests: a real `RtgBitMap` over
/// `pixels`, with no board behind it. graphics.library clears the rows it
/// gathered as it hands them on, and the refresh then fails for want of
/// a board, so a cleared span is what says they were handed on - which
/// is all these tests need to see.
fn boardBitMap(pixels: []u8, width: u32, height: u32) rtg.RtgBitMap {
    return .{
        .pixels = pixels.ptr,
        .width = width,
        .height = height,
        .pitch = width * 2,
        .size_bytes = pixels.len,
        .format = .rgb565,
    };
}

/// A RastPort drawing into `bm`, as a window's is.
fn onBitMap(gb: *GraphicsBase, bm: *rtg.RtgBitMap, extra: ?[*]const TagItem) !*rastport.RastPort {
    var tag_list = [_]TagItem{
        .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(bm) },
        .{ .tag = sdk.utility.TAG_MORE, .data = 0 },
    };
    tag_list[1] = if (extra) |more|
        .{ .tag = sdk.utility.TAG_MORE, .data = @intFromPtr(more) }
    else
        .{};
    const rp = base(gb).CreateRastPortTagList(&tag_list) orelse return error.NoRastPort;
    return @ptrCast(@alignCast(rp));
}

test "BeginDraw, EndDraw: what is drawn between them goes to the display once" {
    const gb = try setUp();
    var pixels: [8 * 8 * 2]u8 = @splat(0);
    var bm = boardBitMap(&pixels, 8, 8);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onBitMap(gb, &bm, &white);
    const gfx = base(gb);

    // Without a batch, each call hands its rows on where it stands, and
    // nothing is left gathered.
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 1, .max_x = 8, .max_y = 2 });
    try testing.expectEqual(@as(u32, 0), bm.dirty_end);

    // With one, two calls on rows that do not touch gather into one span
    // from the first row written to the last, and nothing has gone yet.
    gfx.BeginDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 1), bm.held);
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 1, .max_x = 8, .max_y = 2 });
    try testing.expectEqual(@as(u32, 1), bm.dirty_top);
    try testing.expectEqual(@as(u32, 2), bm.dirty_end);
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 5, .max_x = 8, .max_y = 6 });
    try testing.expectEqual(@as(u32, 1), bm.dirty_top);
    try testing.expectEqual(@as(u32, 6), bm.dirty_end);

    // The end of it hands the span on, which is what clears it.
    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 0), bm.held);
    try testing.expectEqual(@as(u32, 0), bm.dirty_end);

    gfx.FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "BeginDraw, EndDraw: the columns written are gathered with the rows" {
    const gb = try setUp();
    var pixels: [16 * 8 * 2]u8 = @splat(0);
    var bm = boardBitMap(&pixels, 16, 8);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onBitMap(gb, &bm, &white);
    const gfx = base(gb);

    gfx.BeginDraw(@ptrCast(rp));
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 4, .min_y = 1, .max_x = 6, .max_y = 2 });
    try testing.expectEqual(@as(u32, 4), bm.dirty_left);
    try testing.expectEqual(@as(u32, 6), bm.dirty_right);

    // A piece beside it widens what is gathered to take both in.
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 9, .min_y = 3, .max_x = 11, .max_y = 4 });
    try testing.expectEqual(@as(u32, 4), bm.dirty_left);
    try testing.expectEqual(@as(u32, 11), bm.dirty_right);
    try testing.expectEqual(@as(u32, 1), bm.dirty_top);
    try testing.expectEqual(@as(u32, 4), bm.dirty_end);

    // A line hands on no more than the box of its two ends.
    gfx.Move(@ptrCast(rp), 2, 5);
    gfx.Draw(@ptrCast(rp), 3, 6);
    try testing.expectEqual(@as(u32, 2), bm.dirty_left);
    try testing.expectEqual(@as(u32, 7), bm.dirty_end);

    // Past the surface's edge is cut off before it is gathered.
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 12, .min_y = 6, .max_x = 40, .max_y = 7 });
    try testing.expectEqual(@as(u32, 16), bm.dirty_right);

    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 0), bm.dirty_end);

    gfx.FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "BeginDraw, EndDraw: pieces far apart are not welded together" {
    const gb = try setUp();
    // Tall enough that two pieces can be far apart in it.
    var pixels: [8 * 64 * 2]u8 = @splat(0);
    var bm = boardBitMap(&pixels, 8, 64);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onBitMap(gb, &bm, &white);
    const gfx = base(gb);

    gfx.BeginDraw(@ptrCast(rp));
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 1, .max_x = 8, .max_y = 2 });
    try testing.expectEqual(@as(u32, 1), bm.dirty_top);
    try testing.expectEqual(@as(u32, 2), bm.dirty_end);

    // A piece a few rows off joins it: the rows between are worth
    // carrying rather than sending twice.
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 6, .max_x = 8, .max_y = 7 });
    try testing.expectEqual(@as(u32, 1), bm.dirty_top);
    try testing.expectEqual(@as(u32, 7), bm.dirty_end);

    // One far away does not. What was gathered goes - which is what
    // clears it - and the far piece is what is gathered now.
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 50, .max_x = 8, .max_y = 51 });
    try testing.expectEqual(@as(u32, 50), bm.dirty_top);
    try testing.expectEqual(@as(u32, 51), bm.dirty_end);

    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 0), bm.dirty_end);

    gfx.FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

/// A watch hook that counts what it is told, and keeps the last of it.
const Told = struct {
    calls: u32 = 0,
    rect: rtg.RtgRect = .{},

    fn hear(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        _ = object;
        const told: *Told = @ptrCast(@alignCast(hook.data.?));
        told.calls += 1;
        told.rect = @as(*const rtg.RtgRect, @ptrCast(@alignCast(message.?))).*;
        return 0;
    }
};

test "BeginDraw, EndDraw: told rectangles, the sides of a frame go each by itself, and pieces side by side together" {
    const gb = try setUp();
    var pixels: [64 * 64 * 2]u8 = @splat(0);
    var bm = boardBitMap(&pixels, 64, 64);
    var told = Told{};
    var hook = sdk.utility.Hook{ .entry = &Told.hear, .data = &told };
    bm.watch = &hook;
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onBitMap(gb, &bm, &white);
    const gfx = base(gb);

    // Gathered as one box, the four sides would be the whole of it.
    gfx.BeginDraw(@ptrCast(rp));
    gfx.RectFill(@ptrCast(rp), &.{ .max_x = 64, .max_y = 2 });
    gfx.RectFill(@ptrCast(rp), &.{ .min_y = 2, .max_x = 2, .max_y = 62 });
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 62, .min_y = 2, .max_x = 64, .max_y = 62 });
    gfx.RectFill(@ptrCast(rp), &.{ .min_y = 62, .max_x = 64, .max_y = 64 });
    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 4), told.calls);
    try testing.expectEqual(rtg.RtgRect{ .x = 0, .y = 62, .width = 64, .height = 2 }, told.rect);

    // Two letters' worth with a few columns between are one box.
    told = .{};
    gfx.BeginDraw(@ptrCast(rp));
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 4, .min_y = 10, .max_x = 12, .max_y = 26 });
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 20, .min_y = 10, .max_x = 28, .max_y = 26 });
    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 1), told.calls);
    try testing.expectEqual(rtg.RtgRect{ .x = 4, .y = 10, .width = 24, .height = 16 }, told.rect);

    gfx.FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "BeginDraw, EndDraw: they nest, and nothing goes until the last" {
    const gb = try setUp();
    var pixels: [8 * 8 * 2]u8 = @splat(0);
    var bm = boardBitMap(&pixels, 8, 8);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onBitMap(gb, &bm, &white);
    const gfx = base(gb);

    gfx.BeginDraw(@ptrCast(rp));
    gfx.BeginDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 2), bm.held);
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 2, .max_x = 8, .max_y = 3 });

    // The inner end is not the end.
    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 1), bm.held);
    try testing.expectEqual(@as(u32, 3), bm.dirty_end);

    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 0), bm.held);
    try testing.expectEqual(@as(u32, 0), bm.dirty_end);

    // One more end than there were beginnings does nothing.
    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 0), bm.held);

    gfx.FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "BeginDraw, EndDraw: a batch is the buffer's, so another RastPort joins it" {
    const gb = try setUp();
    var pixels: [8 * 8 * 2]u8 = @splat(0);
    var bm = boardBitMap(&pixels, 8, 8);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onBitMap(gb, &bm, &white);
    // A second RastPort on the same buffer, as the one intuition lends a
    // gadget to render with is.
    const other = try onBitMap(gb, &bm, &white);
    const gfx = base(gb);

    gfx.BeginDraw(@ptrCast(rp));
    // Drawn through the other one, and still gathered rather than sent.
    gfx.RectFill(@ptrCast(other), &.{ .min_x = 0, .min_y = 4, .max_x = 8, .max_y = 5 });
    try testing.expectEqual(@as(u32, 4), bm.dirty_top);
    try testing.expectEqual(@as(u32, 5), bm.dirty_end);
    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 0), bm.dirty_end);

    gfx.FreeRastPort(@ptrCast(rp));
    gfx.FreeRastPort(@ptrCast(other));
    try tearDown(gb);
}

test "SetRPAttrs: a RastPort put on another buffer draws there, its pens in that format, its clip all of it, and its batch goes along" {
    const gb = try setUp();
    const gfx = base(gb);
    // A window's RastPort on a 16-bit buffer, narrowed, in a batch that
    // has gathered a row.
    var first_pixels: [8 * 8 * 2]u8 = @splat(0);
    var first = boardBitMap(&first_pixels, 8, 8);
    const red = graphics.penRGB(255, 0, 0);
    const rp = try onBitMap(gb, &first, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = red }, .{} });
    const narrow = graphics.Rect{ .max_x = 4, .max_y = 4 };
    gfx.SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&narrow) }, .{} });
    gfx.BeginDraw(@ptrCast(rp));
    gfx.RectFill(@ptrCast(rp), &.{ .max_x = 2, .max_y = 1 });
    try testing.expectEqual(@as(u32, 1), first.held);
    try testing.expect(first.dirty_end != 0);

    // Put on a wider 32-bit buffer: the old one let go of and what it
    // gathered handed on, the new one held; the clip all of it, the pen
    // packed for it.
    var second_pixels: [16 * 8 * 4]u8 = @splat(0);
    var second = rtg.RtgBitMap{ .pixels = &second_pixels, .width = 16, .height = 8, .pitch = 16 * 4, .size_bytes = second_pixels.len, .format = .bgra32 };
    gfx.SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(&second) }, .{} });
    try testing.expectEqual(graphics.GERR_OK, rp.last_error);
    try testing.expectEqual(@as(u32, 0), first.held);
    try testing.expectEqual(@as(u32, 0), first.dirty_end);
    try testing.expectEqual(@as(u32, 1), second.held);
    try testing.expectEqual(graphics.Rect{ .max_x = 16, .max_y = 8 }, rp.clip);
    try testing.expectEqual(@as(u32, red), rp.fg_packed);
    // Drawn where the old buffer had no room, and only in the new one.
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 12, .min_y = 6, .max_x = 16, .max_y = 8 });
    const at = 7 * 16 * 4 + 15 * 4;
    try testing.expectEqualSlices(u8, &.{ 0, 0, 255, 255 }, second_pixels[at .. at + 4]);
    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 0), second.held);
    try testing.expectEqual(@as(u32, 0), second.dirty_end);

    // A format no pen is packed in: nothing changes, and it says so.
    var third_pixels: [8 * 8]u8 = @splat(0);
    var third = rtg.RtgBitMap{ .pixels = &third_pixels, .width = 8, .height = 8, .pitch = 8, .size_bytes = third_pixels.len, .format = .indexed8 };
    gfx.SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(&third) }, .{} });
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, rp.last_error);
    try testing.expectEqual(&second, rp.bitmap.?);
    try testing.expectEqual(@as(u32, red), rp.fg_packed);

    // Plain memory, no board behind it; a clip after it in the list
    // narrows the whole of it.
    var plain_pixels: [8 * 4 * 2]u8 = @splat(0);
    var plain = memorySurface(&plain_pixels, .rgb565);
    const corner = graphics.Rect{ .min_x = 6, .min_y = 2, .max_x = 20, .max_y = 20 };
    gfx.SetRPAttrs(@ptrCast(rp), &[_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&plain) },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&corner) },
        .{},
    });
    try testing.expect(rp.bitmap == null);
    try testing.expectEqual(graphics.Rect{ .min_x = 6, .min_y = 2, .max_x = 8, .max_y = 4 }, rp.clip);
    gfx.RectFill(@ptrCast(rp), &.{ .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&plain, 7, 3));
    try testing.expectEqual(@as(u16, 0), pixelAt(&plain, 5, 3));

    gfx.FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "BeginDraw, EndDraw: a refresh from outside the batch leaves what it gathered" {
    const gb = try setUp();
    var pixels: [8 * 8 * 2]u8 = @splat(0);
    var bm = boardBitMap(&pixels, 8, 8);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onBitMap(gb, &bm, &white);
    const gfx = base(gb);

    gfx.BeginDraw(@ptrCast(rp));
    gfx.RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 4, .max_x = 8, .max_y = 5 });

    // Someone else hands a row of the same buffer on by hand. That is
    // theirs; the batch's rows are still to go.
    _ = gb.rtg_base.RefreshRect(&bm, &.{ .width = 8, .height = 1 });
    try testing.expectEqual(@as(u32, 4), bm.dirty_top);
    try testing.expectEqual(@as(u32, 5), bm.dirty_end);

    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 0), bm.dirty_end);

    gfx.FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "BeginDraw, EndDraw: nothing drawn sends nothing, and plain memory is untouched" {
    const gb = try setUp();
    var pixels: [8 * 8 * 2]u8 = @splat(0);
    var bm = boardBitMap(&pixels, 8, 8);
    const rp = try onBitMap(gb, &bm, null);
    const gfx = base(gb);

    // A batch with no drawing in it leaves nothing gathered and sends
    // nothing.
    gfx.BeginDraw(@ptrCast(rp));
    gfx.EndDraw(@ptrCast(rp));
    try testing.expectEqual(@as(u32, 0), bm.held);
    try testing.expectEqual(@as(u32, 0), bm.dirty_end);

    // A RastPort on plain memory has no buffer to hand rows to, so the
    // two calls do nothing at all and drawing still works.
    var plain: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&plain, .rgb565);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const memory_rp = try onMemory(gb, &surface, &white);
    gfx.BeginDraw(@ptrCast(memory_rp));
    gfx.RectFill(@ptrCast(memory_rp), &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 1 });
    gfx.EndDraw(@ptrCast(memory_rp));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 0, 0));

    gfx.FreeRastPort(@ptrCast(rp));
    gfx.FreeRastPort(@ptrCast(memory_rp));
    try tearDown(gb);
}

test "Text: a string drawn in several runs is handed on once, as the box it was drawn in" {
    const gb = try setUp();
    // Wider than one run of a string, 1024 columns.
    const width = 1800;
    var pixels: [width * 8 * 2]u8 = @splat(0);
    var bm = boardBitMap(&pixels, width, 8);
    var told = Told{};
    var hook = sdk.utility.Hook{ .entry = &Told.hear, .data = &told };
    bm.watch = &hook;
    const font = base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 8 }) orelse return error.NoFont;
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) },
        .{},
    };
    const rp = try onBitMap(gb, &bm, &tags);
    const gfx = base(gb);

    const letters = "W" ** 200;
    gfx.Move(@ptrCast(rp), 0, 6);
    gfx.Text(@ptrCast(rp), letters, letters.len);
    try testing.expectEqual(@as(u32, 1), told.calls);
    try testing.expectEqual(@as(i32, 0), told.rect.x);
    try testing.expect(told.rect.width > 1024);
    try testing.expectEqual(@as(u32, 0), bm.held);

    gfx.FreeRastPort(@ptrCast(rp));
    base(gb).CloseFont(font);
    try tearDown(gb);
}

test "RectFill: a pen that is not opaque is composed with what is under it" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);

    // Red underneath, opaque.
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const under = try onMemory(gb, &surface, &red);
    base(gb).RectFill(@ptrCast(under), &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 0, 0));

    // Half-covering blue over it: neither red nor blue comes out.
    const half_blue = graphics.penARGB(0x80, 0, 0, 255);
    const shade = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = half_blue },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_BLEND },
        .{},
    };
    const over = try onMemory(gb, &surface, &shade);
    base(gb).RectFill(@ptrCast(over), &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 4 });

    const mixed = pixelAt(&surface, 0, 0);
    try testing.expect(mixed != 0xF800); // not the red that was there
    try testing.expect(mixed != 0x001F); // and not the blue either
    try testing.expect(mixed >> 11 != 0); // some red left
    try testing.expect(mixed & 0x1F != 0); // some blue arrived
    // Outside the fill the red is untouched.
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 5, 0));

    // Under .copy the pen is written whatever its alpha.
    const copied = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = half_blue }, .{} };
    const plain = try onMemory(gb, &surface, &copied);
    base(gb).RectFill(@ptrCast(plain), &.{ .min_x = 5, .min_y = 0, .max_x = 6, .max_y = 1 });
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 5, 0));

    base(gb).FreeRastPort(@ptrCast(under));
    base(gb).FreeRastPort(@ptrCast(over));
    base(gb).FreeRastPort(@ptrCast(plain));
    try tearDown(gb);
}

test "RectFill: the board's engine takes an opaque pen, and nothing else" {
    const gb = try setUp();
    defer kexec.deinit();

    const rb = kernelRtg(gb);
    const rbi: *sdk.interface.rtg.RtgBase = @ptrCast(rb);
    const state = fake.add(rb.sys_base, rbi) orelse return error.NoDriver;
    const brd = fake.makeBoard(state) orelse return error.NoBoard;
    const bm = rbi.AllocBitMap(brd, 8, 4, @intFromEnum(rtg.bitmaps.PixelFormat.rgb565), rtg.bitmaps.RTGBMF_DISPLAYABLE) orelse
        return error.NoBitMap;

    const green = graphics.penRGB(0, 255, 0);
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(bm) },
        .{ .tag = graphics.RPTAG_APen, .data = green },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;

    const before = state.log.fills;
    base(gb).RectFill(rp, &.{ .min_x = 1, .min_y = 0, .max_x = 5, .max_y = 2 });
    // The engine did it, and got the rectangle as width and height.
    try testing.expectEqual(before + 1, state.log.fills);
    try testing.expectEqual(@as(i32, 1), state.log.last_rect.x);
    try testing.expectEqual(@as(i32, 4), state.log.last_rect.width);
    try testing.expectEqual(@as(i32, 2), state.log.last_rect.height);
    // And the rows it touched were handed on.
    try testing.expectEqual(@as(i32, 2), state.log.last_refresh.height);

    // A pen that is not opaque cannot go to an engine that takes a colour
    // word, so it is composed here even though this board has one.
    const shade = [_]TagItem{
        .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(bm) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penARGB(0x40, 0, 0, 255) },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_BLEND },
        .{},
    };
    const soft = base(gb).CreateRastPortTagList(&shade) orelse return error.NoRastPort;
    const fills = state.log.fills;
    base(gb).RectFill(soft, &.{ .min_x = 1, .min_y = 0, .max_x = 5, .max_y = 2 });
    try testing.expectEqual(fills, state.log.fills);

    base(gb).FreeRastPort(rp);
    base(gb).FreeRastPort(soft);
    rbi.FreeBitMap(bm);
    _ = fake.remove(state);
    try tearDown(gb);
}

test "a pen survives a trip into a surface's format and back" {
    for ([_]rtg.bitmaps.PixelFormat{ .bgra32, .rgba32, .rgb24, .bgr24, .rgb565, .argb1555 }) |format| {
        for ([_]graphics.Pen{
            graphics.penRGB(0, 0, 0),
            graphics.penRGB(255, 255, 255),
            graphics.penRGB(255, 0, 0),
            graphics.penRGB(0, 255, 0),
            graphics.penRGB(0, 0, 255),
        }) |pen| {
            const packed_value = rastport.packPen(format, pen).?;
            // All-ones in a narrow channel has to come back as 0xFF, or a
            // pixel read out and written back would drift.
            try testing.expectEqual(pen, rastport.unpackPen(format, packed_value));
        }
    }
}

test "SetRPAttrs: what makes a RastPort also changes one" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const rp = try onMemory(gb, &surface, null);

    // The pen and its packed copy move together, or the drawing path
    // would keep writing the old colour.
    const blue = graphics.penRGB(0, 0, 255);
    const change = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = blue },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_BLEND },
        .{},
    };
    base(gb).SetRPAttrs(@ptrCast(rp), &change);
    try testing.expectEqual(blue, rp.fg_pen);
    try testing.expectEqual(@as(u32, 0x001F), rp.fg_packed);
    try testing.expectEqual(graphics.DRMD_BLEND, rp.draw_mode);

    base(gb).RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 0, .max_x = 1, .max_y = 1 });
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 0, 0));

    // A clip set afterwards is clamped, exactly as one set at birth is.
    const big = graphics.Rect{ .min_x = -5, .min_y = -5, .max_x = 500, .max_y = 500 };
    const wide = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&big) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &wide);
    try testing.expectEqual(@as(i32, 0), rp.clip.min_x);
    try testing.expectEqual(@as(i32, 8), rp.clip.max_x);
    try testing.expectEqual(@as(i32, 4), rp.clip.max_y);

    // A board is not a buffer to put it on - it is never looked at - and
    // a tag it does not know is passed over rather than refused.
    var other: [32]u8 = @splat(0);
    var elsewhere = memorySurface(&other, .rgb565);
    const passed = [_]TagItem{
        .{ .tag = graphics.RPTAG_Board, .data = @intFromPtr(&elsewhere) },
        .{ .tag = sdk.utility.TAG_USER + 999_999, .data = 1 },
        .{},
    };
    base(gb).SetRPAttrs(@ptrCast(rp), &passed);
    try testing.expectEqual(&surface, rp.surface);
    try testing.expectEqual(graphics.GERR_OK, rp.last_error);

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "GetRPAttrs: ti_Data is where the answer goes" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const clip = graphics.Rect{ .min_x = 1, .min_y = 1, .max_x = 5, .max_y = 3 };
    const made = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) },
        .{},
    };
    const rp = try onMemory(gb, &surface, &made);

    var pen: graphics.Pen = 0;
    var mode: u32 = 99;
    var format: u32 = 99;
    var got_clip: graphics.Rect = .{};
    var bounds: graphics.Rect = .{};
    var bitmap: usize = 12345;
    const ask = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&pen) },
        .{ .tag = graphics.RPTAG_DrMd, .data = @intFromPtr(&mode) },
        .{ .tag = graphics.RPTAG_Format, .data = @intFromPtr(&format) },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&got_clip) },
        .{ .tag = graphics.RPTAG_Bounds, .data = @intFromPtr(&bounds) },
        .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(&bitmap) },
        .{},
    };
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);

    try testing.expectEqual(graphics.penRGB(255, 0, 0), pen);
    try testing.expectEqual(@as(u32, graphics.DRMD_JAM1), mode);
    try testing.expectEqual(@as(u32, @intFromEnum(rtg.bitmaps.PixelFormat.rgb565)), format);
    try testing.expectEqual(clip, got_clip);
    // The bounds are the surface's whole rectangle - the only way to find
    // out how big a display is.
    try testing.expectEqual(graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 }, bounds);
    // Plain memory has no board behind it.
    try testing.expectEqual(@as(usize, 0), bitmap);

    // A null ti_Data is passed over rather than written through.
    const null_data = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = 0 }, .{} };
    base(gb).GetRPAttrs(@ptrCast(rp), &null_data);

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

/// A backfill hook for the erase tests: it paints green and remembers what
/// it was asked to paint.
const Filler = struct {
    var calls: u32 = 0;
    var asked: graphics.Rect = .{};

    fn paint(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        const gb: *interface.GraphicsBase = @ptrCast(@alignCast(hook.data.?));
        const rp: *graphics.RastPort = @ptrCast(@alignCast(object.?));
        const msg: *graphics.BackFillMsg = @ptrCast(@alignCast(message.?));
        calls += 1;
        asked = msg.area;
        const green = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 255, 0) }, .{} };
        gb.SetRPAttrs(rp, &green);
        gb.RectFill(rp, &msg.area);
        return 0;
    }
};

test "EraseRect: the hook, the background pen, or nothing at all" {
    const gb = try setUp();
    defer kexec.deinit();
    const it = base(gb);

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const rp = try onMemory(gb, &surface, &red);
    const area = graphics.Rect{ .min_x = 1, .min_y = 1, .max_x = 4, .max_y = 3 };

    // Nothing said how, so the RastPort's own background pen - and only
    // inside the rectangle asked for.
    it.EraseRect(@ptrCast(rp), &area);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 2, 2));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 4, 2));

    // A hook of the caller's: asked once, for exactly that area, and what
    // it paints is what lands.
    Filler.calls = 0;
    var hook = sdk.utility.Hook{ .entry = &Filler.paint, .data = it };
    const with_hook = [_]TagItem{ .{ .tag = graphics.RPTAG_BackFill, .data = @intFromPtr(&hook) }, .{} };
    it.SetRPAttrs(@ptrCast(rp), &with_hook);
    it.EraseRect(@ptrCast(rp), &area);
    try testing.expectEqual(@as(u32, 1), Filler.calls);
    try testing.expectEqual(area, Filler.asked);
    try testing.expectEqual(@as(u16, 0x07E0), pixelAt(&surface, 2, 2));

    // And it reads back as it was set.
    var back: usize = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_BackFill, .data = @intFromPtr(&back) }, .{} };
    it.GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(@intFromPtr(&hook), back);

    // Asked for nothing: the hook is not called and no pixel is written.
    Filler.calls = 0;
    const none = [_]TagItem{ .{ .tag = graphics.RPTAG_BackFill, .data = graphics.BACKFILL_NONE }, .{} };
    it.SetRPAttrs(@ptrCast(rp), &none);
    it.EraseRect(@ptrCast(rp), &area);
    try testing.expectEqual(@as(u32, 0), Filler.calls);
    try testing.expectEqual(@as(u16, 0x07E0), pixelAt(&surface, 2, 2)); // as the hook left it

    // A RastPort left in COMPLEMENT still gets a plain backfill, and keeps
    // the pen and the mode it had: an erase is passing through.
    const odd = [_]TagItem{
        .{ .tag = graphics.RPTAG_BackFill, .data = 0 },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 0, 255) },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_COMPLEMENT },
        .{},
    };
    it.SetRPAttrs(@ptrCast(rp), &odd);
    it.EraseRect(@ptrCast(rp), &area);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 2, 2));
    var pen_now: usize = 0;
    var mode_now: usize = 0;
    const ask2 = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&pen_now) },
        .{ .tag = graphics.RPTAG_DrMd, .data = @intFromPtr(&mode_now) },
        .{},
    };
    it.GetRPAttrs(@ptrCast(rp), &ask2);
    try testing.expectEqual(@as(usize, graphics.penRGB(0, 0, 255)), pen_now);
    try testing.expectEqual(@as(usize, graphics.DRMD_COMPLEMENT), mode_now);

    it.FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "AllocBitMap: memory of one's own, and its format from a friend" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const screen = try onMemory(gb, &surface, null);

    const tags = [_]TagItem{
        .{ .tag = graphics.BMTAG_Width, .data = 6 },
        .{ .tag = graphics.BMTAG_Height, .data = 3 },
        .{ .tag = graphics.BMTAG_Friend, .data = @intFromPtr(screen) },
        .{ .tag = graphics.BMTAG_Clear, .data = 1 },
        .{},
    };
    const bm = base(gb).AllocBitMapTagList(&tags) orelse return error.NoBitMap;

    try testing.expectEqual(@as(u32, 6), bm.width);
    try testing.expectEqual(@as(u32, 3), bm.height);
    // The friend's format, so the two can be moved between as they are.
    try testing.expectEqual(rtg.bitmaps.PixelFormat.rgb565, bm.format);
    try testing.expect(bm.pitch >= 12);
    // Cleared, and the pixels are behind the header on a line boundary.
    try testing.expectEqual(@as(usize, 0), @intFromPtr(bm.pixels.?) % 64);
    try testing.expect(@intFromPtr(bm.pixels.?) > @intFromPtr(bm));
    for (bm.pixels.?[0..bm.size_bytes]) |byte| try testing.expectEqual(@as(u8, 0), byte);

    // Nothing without a size, and nothing in a format no pen fits.
    const no_size = [_]TagItem{ .{ .tag = graphics.BMTAG_Width, .data = 4 }, .{} };
    try testing.expect(base(gb).AllocBitMapTagList(&no_size) == null);
    const bad = [_]TagItem{
        .{ .tag = graphics.BMTAG_Width, .data = 4 },
        .{ .tag = graphics.BMTAG_Height, .data = 4 },
        .{ .tag = graphics.BMTAG_Format, .data = @intFromEnum(rtg.bitmaps.PixelFormat.indexed8) },
        .{},
    };
    try testing.expect(base(gb).AllocBitMapTagList(&bad) == null);

    base(gb).FreeBitMap(bm);
    base(gb).FreeBitMap(null);
    base(gb).FreeRastPort(@ptrCast(screen));
    try tearDown(gb);
}

test "BMTAG_Alpha: a layer that keeps its alpha, drawn on and laid over a window as it would have been drawn there" {
    const gb = try setUp();
    defer kexec.deinit();

    const tags = [_]TagItem{
        .{ .tag = graphics.BMTAG_Width, .data = 4 },
        .{ .tag = graphics.BMTAG_Height, .data = 2 },
        .{ .tag = graphics.BMTAG_Alpha, .data = 1 },
        .{},
    };
    const layer = base(gb).AllocBitMapTagList(&tags) orelse return error.NoBitMap;
    // bgra32, cleared to nothing, and it says it keeps its alpha.
    try testing.expectEqual(rtg.bitmaps.PixelFormat.bgra32, layer.format);
    try testing.expect(layer.flags & rtg.bitmaps.PIXMAPF_ALPHA != 0);
    for (layer.pixels.?[0..layer.size_bytes]) |byte| try testing.expectEqual(@as(u8, 0), byte);

    // Half red, then half blue over its left half.
    const blend = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(layer) },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_BLEND },
        .{ .tag = graphics.RPTAG_APen, .data = 0x80FF_0000 },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&blend) orelse return error.NoRastPort;
    base(gb).RectFill(rp, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 1 });
    // Over nothing a pen is itself, alpha and all - not mixed with black.
    try testing.expectEqual(@as(u32, 0x80FF_0000), pen32At(layer, 3, 0));
    try testing.expectEqual(@as(u32, 0), pen32At(layer, 0, 1));
    base(gb).SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = 0x8000_00FF }, .{} });
    base(gb).RectFill(rp, &.{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 2 });
    // Two halves make three quarters; the blue on top counts the more.
    try testing.expectEqual(@as(u32, 0xC055_00AA), pen32At(layer, 0, 0));
    try testing.expectEqual(@as(u32, 0x8000_00FF), pen32At(layer, 1, 1));

    // The same two drawn straight on to a white window, and the layer laid
    // over another white one: the two windows come out alike, to the
    // rounding of a step.
    var direct_pixels: [4 * 2 * 4]u8 = @splat(0xFF);
    var direct = sizedSurface(&direct_pixels, .bgra32, 4, 2);
    var laid_pixels: [4 * 2 * 4]u8 = @splat(0xFF);
    var laid = sizedSurface(&laid_pixels, .bgra32, 4, 2);
    const window = try onMemory(gb, &direct, blend[1..].ptr);
    base(gb).RectFill(@ptrCast(window), &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 1 });
    base(gb).SetRPAttrs(@ptrCast(window), &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = 0x8000_00FF }, .{} });
    base(gb).RectFill(@ptrCast(window), &.{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 2 });
    const other = try onMemory(gb, &laid, null);
    base(gb).BlendPixelArray(@ptrCast(other), layer.pixels.?, layer.pitch, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), 0, 0, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 2 });
    for (0..2) |y| for (0..4) |x| {
        const a = pen32At(&direct, @intCast(x), @intCast(y));
        const b = pen32At(&laid, @intCast(x), @intCast(y));
        inline for (.{ 0, 8, 16, 24 }) |shift| {
            const da: i32 = @intCast(a >> shift & 0xFF);
            const db: i32 = @intCast(b >> shift & 0xFF);
            try testing.expect(@abs(da - db) <= 1);
        }
    };

    // A layer in a format without an alpha is refused.
    const bad = [_]TagItem{
        .{ .tag = graphics.BMTAG_Width, .data = 4 },
        .{ .tag = graphics.BMTAG_Height, .data = 4 },
        .{ .tag = graphics.BMTAG_Alpha, .data = 1 },
        .{ .tag = graphics.BMTAG_Format, .data = @intFromEnum(rtg.bitmaps.PixelFormat.rgb565) },
        .{},
    };
    try testing.expect(base(gb).AllocBitMapTagList(&bad) == null);

    base(gb).FreeRastPort(rp);
    base(gb).FreeRastPort(@ptrCast(window));
    base(gb).FreeRastPort(@ptrCast(other));
    base(gb).FreeBitMap(layer);
    try tearDown(gb);
}

test "BltRastPort: what was covered can be kept and put back" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const screen = try onMemory(gb, &surface, &red);
    base(gb).RectFill(@ptrCast(screen), &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });

    // Somewhere to keep a 4x2 corner of it.
    const tags = [_]TagItem{
        .{ .tag = graphics.BMTAG_Width, .data = 4 },
        .{ .tag = graphics.BMTAG_Height, .data = 2 },
        .{ .tag = graphics.BMTAG_Friend, .data = @intFromPtr(screen) },
        .{},
    };
    const saved = base(gb).AllocBitMapTagList(&tags) orelse return error.NoBitMap;
    const saved_tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(saved) }, .{} };
    const saved_rp = base(gb).CreateRastPortTagList(&saved_tags) orelse return error.NoRastPort;

    const box = graphics.Rect{ .min_x = 2, .min_y = 1, .max_x = 6, .max_y = 3 };
    base(gb).BltRastPort(@ptrCast(screen), saved_rp, &box, 0, 0);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(saved, 0, 0));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(saved, 3, 1));

    // Draw over the screen, then put the kept part back.
    const blue = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 0, 255) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(screen), &blue);
    base(gb).RectFill(@ptrCast(screen), &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 2, 1));

    base(gb).BltRastPort(saved_rp, @ptrCast(screen), &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 2 }, 2, 1);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 2, 1));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 5, 2));
    // Only where it was put back: the rest is still blue.
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 1, 1));
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 6, 2));

    base(gb).FreeRastPort(saved_rp);
    base(gb).FreeBitMap(saved);
    base(gb).FreeRastPort(@ptrCast(screen));
    try tearDown(gb);
}

test "BltRastPort: clipped by the destination, and safe over itself" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onMemory(gb, &surface, &white);
    base(gb).RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 1 });

    // Over itself, moving right and down: a memmove, not a memcpy.
    base(gb).BltRastPort(@ptrCast(rp), @ptrCast(rp), &.{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 1 }, 1, 1);
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 1, 1));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 2, 1));

    // Landing past the edge writes only what fits, and nothing at all when
    // none of it does.
    base(gb).BltRastPort(@ptrCast(rp), @ptrCast(rp), &.{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 1 }, 7, 3);
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 7, 3));
    base(gb).BltRastPort(@ptrCast(rp), @ptrCast(rp), &.{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 1 }, 20, 20);

    // A different format is refused rather than half-converted.
    var other: [8 * 4 * 4]u8 = @splat(0);
    var wide = memorySurface(&other, .bgra32);
    const wide_rp = try onMemory(gb, &wide, null);
    base(gb).BltRastPort(@ptrCast(rp), @ptrCast(wide_rp), &.{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 1 }, 0, 0);
    for (other) |byte| try testing.expectEqual(@as(u8, 0), byte);

    base(gb).FreeRastPort(@ptrCast(rp));
    base(gb).FreeRastPort(@ptrCast(wide_rp));
    try tearDown(gb);
}

/// A pixel of a 16-bit surface set, as `pixelAt` reads it.
fn putPixel(surface: *rtg.Surface, x: u32, y: u32, value: u16) void {
    const at = surface.pixels.? + @as(usize, y) * surface.pitch + x * 2;
    at[0] = @truncate(value);
    at[1] = @truncate(value >> 8);
}

test "BltRastPort: a layer's RastPort is read through its targets - each part from where it is kept, a mask with it, and over itself in the direction of travel" {
    const gb = try setUp();
    defer kexec.deinit();

    // The display's buffer, which the layers share, and where the covered
    // part of one is kept.
    var screen_pixels: [16 * 8 * 2]u8 = @splat(0);
    var screen = sizedSurface(&screen_pixels, .rgb565, 16, 8);
    var kept_pixels: [8 * 4 * 2]u8 = @splat(0);
    var kept = memorySurface(&kept_pixels, .rgb565);

    // A layer 8 by 4 at (8,2), its right half covered and kept: as in
    // "clip targets" above. Its left half red on the display, its right
    // half blue where it is kept, and the display's corner - where the
    // layer's own coordinates fall on the display - green.
    var covered = graphics.ClipTarget{ .rect = .{ .min_x = 4, .min_y = 0, .max_x = 8, .max_y = 4 }, .surface = &kept, .dx = -4, .dy = 0 };
    var shown = graphics.ClipTarget{ .rect = .{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 4 }, .surface = &screen, .dx = 8, .dy = 2, .next = &covered };
    const whole = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 };
    const layer_tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&whole) },
        .{ .tag = graphics.RPTAG_ClipTargets, .data = @intFromPtr(&shown) },
        .{},
    };
    const layer = try onMemory(gb, &screen, &layer_tags);
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const blue = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 0, 255) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(layer), &red);
    base(gb).RectFill(@ptrCast(layer), &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 4 });
    base(gb).SetRPAttrs(@ptrCast(layer), &blue);
    base(gb).RectFill(@ptrCast(layer), &.{ .min_x = 4, .min_y = 0, .max_x = 8, .max_y = 4 });
    for (0..8) |x| for (0..4) |y| putPixel(&screen, @intCast(x), @intCast(y), 0x07E0);

    // Kept aside whole, as intuition keeps what is under a gadget: the
    // red and the blue, never the green.
    var aside_pixels: [8 * 4 * 2]u8 = @splat(0);
    var aside = memorySurface(&aside_pixels, .rgb565);
    const aside_rp = try onMemory(gb, &aside, null);
    base(gb).BltRastPort(@ptrCast(layer), @ptrCast(aside_rp), &whole, 0, 0);
    for (0..8) |x| for (0..4) |y| {
        const want: u16 = if (x < 4) 0xF800 else 0x001F;
        try testing.expectEqual(want, pixelAt(&aside, @intCast(x), @intCast(y)));
    };
    // A part across both, landing elsewhere.
    @memset(&aside_pixels, 0);
    base(gb).BltRastPort(@ptrCast(layer), @ptrCast(aside_rp), &.{ .min_x = 2, .min_y = 1, .max_x = 6, .max_y = 3 }, 1, 0);
    try testing.expectEqual(@as(u16, 0), pixelAt(&aside, 0, 0));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&aside, 1, 0));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&aside, 2, 1));
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&aside, 3, 0));
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&aside, 4, 1));
    try testing.expectEqual(@as(u16, 0), pixelAt(&aside, 5, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&aside, 1, 2));

    // A mask read at each piece's place in it: the first and the last
    // pixel of the top row, one from each piece.
    @memset(&aside_pixels, 0);
    const ends = [_]u8{0b1000_0001};
    base(gb).BltMaskRastPort(@ptrCast(layer), @ptrCast(aside_rp), &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 1 }, 0, 0, &ends, 1);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&aside, 0, 0));
    for (1..7) |x| try testing.expectEqual(@as(u16, 0), pixelAt(&aside, @intCast(x), 0));
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&aside, 7, 0));

    // A part kept nowhere - a simple layer's covered half - lands nothing.
    shown.next = null;
    @memset(&aside_pixels, 0);
    base(gb).BltRastPort(@ptrCast(layer), @ptrCast(aside_rp), &whole, 0, 0);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&aside, 3, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&aside, 4, 0));

    // Shown in two pieces on the display, moved right over itself: the
    // right piece is read before the left one writes over it.
    var right = graphics.ClipTarget{ .rect = .{ .min_x = 4, .min_y = 0, .max_x = 8, .max_y = 4 }, .surface = &screen, .dx = 8, .dy = 2 };
    shown.next = &right;
    for (0..8) |x| putPixel(&screen, @intCast(8 + x), 2, @intCast(x + 1));
    base(gb).BltRastPort(@ptrCast(layer), @ptrCast(layer), &.{ .min_x = 0, .min_y = 0, .max_x = 6, .max_y = 1 }, 2, 0);
    const moved = [_]u16{ 1, 2, 1, 2, 3, 4, 5, 6 };
    for (moved, 0..) |want, x| try testing.expectEqual(want, pixelAt(&screen, @intCast(8 + x), 2));

    base(gb).FreeRastPort(@ptrCast(aside_rp));
    base(gb).FreeRastPort(@ptrCast(layer));
    try tearDown(gb);
}

test "Move and Draw: both ends drawn, and the point follows the line" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onMemory(gb, &surface, &white);

    // A horizontal run: both ends are drawn, so 0..3 is four pixels.
    base(gb).Move(@ptrCast(rp), 0, 0);
    base(gb).Draw(@ptrCast(rp), 3, 0);
    for (0..4) |x| try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, @intCast(x), 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 4, 0));
    // The point is where the line ended.
    try testing.expectEqual(@as(i32, 3), rp.cp_x);

    // A diagonal, and the point follows it again.
    base(gb).Draw(@ptrCast(rp), 6, 3);
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 6, 3));
    try testing.expectEqual(@as(i32, 6), rp.cp_x);
    try testing.expectEqual(@as(i32, 3), rp.cp_y);

    // One place, one pixel.
    base(gb).Move(@ptrCast(rp), 7, 0);
    base(gb).Draw(@ptrCast(rp), 7, 0);
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 7, 0));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "Draw: clipped at the edges, and the point moves even when nothing does" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onMemory(gb, &surface, &white);

    // From well outside to well outside, straight through: what is inside
    // is drawn and nothing runs off the end of a row.
    base(gb).Move(@ptrCast(rp), -20, 2);
    base(gb).Draw(@ptrCast(rp), 40, 2);
    for (0..8) |x| try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, @intCast(x), 2));
    // The row above and below are untouched, so nothing wrapped.
    for (0..8) |x| try testing.expectEqual(@as(u16, 0), pixelAt(&surface, @intCast(x), 1));

    // Entirely outside draws nothing, and the point still moves - it is
    // where the next Draw starts from, not where this one reached.
    base(gb).Move(@ptrCast(rp), -50, -50);
    base(gb).Draw(@ptrCast(rp), -10, -40);
    try testing.expectEqual(@as(i32, -10), rp.cp_x);
    try testing.expectEqual(@as(i32, -40), rp.cp_y);
    for (0..8) |x| try testing.expectEqual(@as(u16, 0), pixelAt(&surface, @intCast(x), 0));

    // A clip narrows a line as it narrows a fill.
    const clip = graphics.Rect{ .min_x = 2, .min_y = 0, .max_x = 5, .max_y = 4 };
    const narrowed = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &narrowed);
    base(gb).Move(@ptrCast(rp), 0, 0);
    base(gb).Draw(@ptrCast(rp), 7, 0);
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 1, 0));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 2, 0));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 4, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 5, 0));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "RPTAG_Cursor reads and writes the current point" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const rp = try onMemory(gb, &surface, null);

    const put = graphics.Point{ .x = 5, .y = 2 };
    const set = [_]TagItem{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&put) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &set);
    try testing.expectEqual(@as(i32, 5), rp.cp_x);

    base(gb).Move(@ptrCast(rp), 1, 3);
    var got: graphics.Point = .{};
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&got) }, .{} };
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.Point{ .x = 1, .y = 3 }, got);

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "what went wrong: in the RastPort, and through a pointer when there is none" {
    const gb = try setUp();
    defer kexec.deinit();

    // A creation call has no RastPort to put it in, so it writes through.
    var why: i32 = 12345;
    const no_display = [_]TagItem{
        .{ .tag = graphics.RPTAG_ErrorPtr, .data = @intFromPtr(&why) },
        .{},
    };
    try testing.expect(base(gb).CreateRastPortTagList(&no_display) == null);
    try testing.expectEqual(graphics.GERR_NO_DISPLAY, why);

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var bad = memorySurface(&pixels, .indexed8);
    const unpackable = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&bad) },
        .{ .tag = graphics.RPTAG_ErrorPtr, .data = @intFromPtr(&why) },
        .{},
    };
    try testing.expect(base(gb).CreateRastPortTagList(&unpackable) == null);
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, why);

    // A call that worked says so, so what is read is the call just made.
    var surface = memorySurface(&pixels, .rgb565);
    const good = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_ErrorPtr, .data = @intFromPtr(&why) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&good) orelse return error.NoRastPort;
    try testing.expectEqual(graphics.GERR_OK, why);

    // A bitmap reports the same way, through its own tag.
    var bm_why: i32 = 0;
    const no_size = [_]TagItem{
        .{ .tag = graphics.BMTAG_Width, .data = 4 },
        .{ .tag = graphics.BMTAG_ErrorPtr, .data = @intFromPtr(&bm_why) },
        .{},
    };
    try testing.expect(base(gb).AllocBitMapTagList(&no_size) == null);
    try testing.expectEqual(graphics.GERR_BAD_SIZE, bm_why);

    // A blit across two formats did nothing, and now says why.
    var wide_pixels: [8 * 4 * 4]u8 = @splat(0);
    var wide = memorySurface(&wide_pixels, .bgra32);
    const wide_rp = try onMemory(gb, &wide, null);
    base(gb).BltRastPort(@ptrCast(wide_rp), rp, &.{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 1 }, 0, 0);

    var err: i32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&err) }, .{} };
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, err);

    // Reading it does not clear it: GetRPAttrs is the one call that leaves
    // it alone, or a read would be no read at all.
    err = 0;
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, err);

    // The next call that works clears it.
    base(gb).RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 0, .max_x = 1, .max_y = 1 });
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_OK, err);

    // Every code has words, and one that does not exist still has some.
    try testing.expectEqualStrings("out of memory", std.mem.span(base(gb).GraphicsErrorText(graphics.GERR_NO_MEMORY)));
    try testing.expectEqualStrings("unknown error", std.mem.span(base(gb).GraphicsErrorText(-9999)));

    base(gb).FreeRastPort(@ptrCast(rp));
    base(gb).FreeRastPort(@ptrCast(wide_rp));
    try tearDown(gb);
}

/// The area of a region as its rectangles claim it: the sum of theirs.
fn claimedArea(region: *graphics.Region) i32 {
    const r: *regions.Region = @ptrCast(@alignCast(region));
    var total: i32 = 0;
    var at = r.head;
    while (at) |piece| : (at = piece.next) {
        total += piece.bounds.width() * piece.bounds.height();
    }
    return total;
}

/// The area as the region actually answers for it: every point in a grid
/// big enough to hold it, asked one at a time.
fn walkedArea(gb: *GraphicsBase, region: *graphics.Region, size: i32) i32 {
    var total: i32 = 0;
    var y: i32 = -2;
    while (y < size) : (y += 1) {
        var x: i32 = -2;
        while (x < size) : (x += 1) {
            if (base(gb).PointInRegion(region, x, y)) total += 1;
        }
    }
    return total;
}

/// The invariant that matters: the rectangles of a region never overlap.
///
/// If two of them did, the area they claim between them would be more than
/// the number of points actually inside. Checking it after every operation
/// is worth more than any number of examples, because overlap is the one
/// way a region can be wrong while looking right.
fn expectDisjoint(gb: *GraphicsBase, region: *graphics.Region, size: i32) !void {
    try testing.expectEqual(walkedArea(gb, region, size), claimedArea(region));
}

test "regions: a rectangle at a time, and never two covering one point" {
    const gb = try setUp();
    defer kexec.deinit();

    const region = base(gb).NewRegion() orelse return error.NoRegion;
    // Empty: nothing is inside and it claims nothing.
    try testing.expect(!base(gb).PointInRegion(region, 0, 0));
    try testing.expectEqual(@as(i32, 0), claimedArea(region));

    try testing.expect(base(gb).OrRectRegion(region, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 4 }));
    try testing.expectEqual(@as(i32, 16), claimedArea(region));
    try testing.expect(base(gb).PointInRegion(region, 3, 3));
    // Half-open: the far edge is outside.
    try testing.expect(!base(gb).PointInRegion(region, 4, 0));
    try expectDisjoint(gb, region, 12);

    // Overlapping the first: the shared part must be counted once.
    try testing.expect(base(gb).OrRectRegion(region, &.{ .min_x = 2, .min_y = 2, .max_x = 6, .max_y = 6 }));
    try testing.expectEqual(@as(i32, 28), claimedArea(region));
    try expectDisjoint(gb, region, 12);

    // A hole through the middle of both.
    try testing.expect(base(gb).ClearRectRegion(region, &.{ .min_x = 1, .min_y = 1, .max_x = 5, .max_y = 5 }));
    try testing.expect(!base(gb).PointInRegion(region, 3, 3));
    try testing.expect(base(gb).PointInRegion(region, 0, 0));
    try testing.expect(base(gb).PointInRegion(region, 5, 5));
    try expectDisjoint(gb, region, 12);

    base(gb).DisposeRegion(region);
    base(gb).DisposeRegion(null);
    try tearDown(gb);
}

test "regions: and, sub and xor, against a rectangle and against a region" {
    const gb = try setUp();
    defer kexec.deinit();

    const a = base(gb).NewRegion() orelse return error.NoRegion;
    try testing.expect(base(gb).OrRectRegion(a, &.{ .min_x = 0, .min_y = 0, .max_x = 6, .max_y = 6 }));
    try testing.expect(base(gb).AndRectRegion(a, &.{ .min_x = 2, .min_y = 2, .max_x = 8, .max_y = 4 }));
    // What is left is only the overlap.
    try testing.expectEqual(@as(i32, 8), claimedArea(a));
    try testing.expect(base(gb).PointInRegion(a, 2, 2));
    try testing.expect(!base(gb).PointInRegion(a, 1, 2));
    try testing.expect(!base(gb).PointInRegion(a, 2, 4));
    try expectDisjoint(gb, a, 12);

    // Xor with a rectangle overlapping half of it: the shared half goes,
    // the rest of the rectangle arrives.
    try testing.expect(base(gb).XorRectRegion(a, &.{ .min_x = 4, .min_y = 2, .max_x = 10, .max_y = 4 }));
    try testing.expect(base(gb).PointInRegion(a, 2, 2));
    try testing.expect(!base(gb).PointInRegion(a, 4, 2));
    try testing.expect(base(gb).PointInRegion(a, 9, 3));
    try expectDisjoint(gb, a, 14);

    // Region against region.
    const b = base(gb).NewRegion() orelse return error.NoRegion;
    try testing.expect(base(gb).OrRectRegion(b, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 4 }));
    const c = base(gb).NewRegion() orelse return error.NoRegion;
    try testing.expect(base(gb).OrRectRegion(c, &.{ .min_x = 2, .min_y = 0, .max_x = 6, .max_y = 2 }));

    try testing.expect(base(gb).SubRegionRegion(c, b));
    try testing.expect(!base(gb).PointInRegion(b, 3, 1));
    try testing.expect(base(gb).PointInRegion(b, 1, 1));
    try testing.expect(base(gb).PointInRegion(b, 3, 3));
    try expectDisjoint(gb, b, 10);

    try testing.expect(base(gb).OrRegionRegion(c, b));
    try testing.expect(base(gb).PointInRegion(b, 3, 1));
    try testing.expect(base(gb).PointInRegion(b, 5, 1));
    try expectDisjoint(gb, b, 10);

    try testing.expect(base(gb).AndRegionRegion(c, b));
    // Only what both hold.
    try testing.expectEqual(@as(i32, 8), claimedArea(b));
    try testing.expect(base(gb).PointInRegion(b, 5, 1));
    try testing.expect(!base(gb).PointInRegion(b, 1, 1));
    try expectDisjoint(gb, b, 10);

    base(gb).DisposeRegion(a);
    base(gb).DisposeRegion(b);
    base(gb).DisposeRegion(c);
    try tearDown(gb);
}

test "regions: the rectangles read back out, counted and in order" {
    const gb = try setUp();
    defer kexec.deinit();

    const region = base(gb).NewRegion().?;
    // An empty region has none, which is also how to ask whether it is.
    try testing.expectEqual(@as(u32, 0), base(gb).RegionRectangles(region, null, 0));

    // Put them in bottom-up and right-to-left, so the order out cannot be
    // the order in.
    _ = base(gb).OrRectRegion(region, &.{ .min_x = 40, .min_y = 20, .max_x = 50, .max_y = 30 });
    _ = base(gb).OrRectRegion(region, &.{ .min_x = 10, .min_y = 20, .max_x = 20, .max_y = 30 });
    _ = base(gb).OrRectRegion(region, &.{ .min_x = 0, .min_y = 0, .max_x = 5, .max_y = 5 });

    const count = base(gb).RegionRectangles(region, null, 0);
    try testing.expectEqual(@as(u32, 3), count);

    var out: [3]graphics.Rect = undefined;
    try testing.expectEqual(count, base(gb).RegionRectangles(region, &out, out.len));
    // Sorted by the top edge, then by the left.
    try testing.expectEqual(@as(i32, 0), out[0].min_y);
    try testing.expectEqual(@as(i32, 10), out[1].min_x);
    try testing.expectEqual(@as(i32, 40), out[2].min_x);

    // Asking for fewer than there are still answers how many there are,
    // and writes the first ones **in order** - not whichever happened to
    // be at the head of the list, which is what a caller with room for one
    // is asking for.
    var one: [1]graphics.Rect = .{.{ .min_x = -1 }};
    try testing.expectEqual(@as(u32, 3), base(gb).RegionRectangles(region, &one, 1));
    try testing.expectEqual(@as(i32, 0), one[0].min_x);
    try testing.expectEqual(@as(i32, 0), one[0].min_y);
    var two: [2]graphics.Rect = undefined;
    try testing.expectEqual(@as(u32, 3), base(gb).RegionRectangles(region, &two, 2));
    try testing.expectEqual(@as(i32, 0), two[0].min_y);
    try testing.expectEqual(@as(i32, 10), two[1].min_x);
    // And none at all is legal: it is how the count is asked for.
    try testing.expectEqual(@as(u32, 3), base(gb).RegionRectangles(region, &one, 0));

    base(gb).DisposeRegion(region);
    try tearDown(gb);
}

test "regions: offset moves all of it, and clear leaves it usable" {
    const gb = try setUp();
    defer kexec.deinit();

    const region = base(gb).NewRegion() orelse return error.NoRegion;
    try testing.expect(base(gb).OrRectRegion(region, &.{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 2 }));
    try testing.expect(base(gb).OrRectRegion(region, &.{ .min_x = 4, .min_y = 4, .max_x = 6, .max_y = 6 }));
    const before = claimedArea(region);

    base(gb).OffsetRegion(region, 3, 1);
    try testing.expectEqual(before, claimedArea(region));
    try testing.expect(base(gb).PointInRegion(region, 3, 1));
    try testing.expect(!base(gb).PointInRegion(region, 0, 0));
    try testing.expect(base(gb).PointInRegion(region, 7, 5));
    try expectDisjoint(gb, region, 14);

    // An empty region takes an offset without minding, and stays empty.
    base(gb).ClearRegion(region);
    try testing.expectEqual(@as(i32, 0), claimedArea(region));
    base(gb).OffsetRegion(region, 100, 100);
    try testing.expect(!base(gb).PointInRegion(region, 100, 100));

    // And it can be built up again afterwards.
    try testing.expect(base(gb).OrRectRegion(region, &.{ .min_x = 1, .min_y = 1, .max_x = 3, .max_y = 3 }));
    try testing.expectEqual(@as(i32, 4), claimedArea(region));
    try expectDisjoint(gb, region, 8);

    base(gb).DisposeRegion(region);
    try tearDown(gb);
}

test "a clip region cuts every drawing call, and nothing above it changed" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onMemory(gb, &surface, &white);

    // Two squares with a gap between them.
    const region = base(gb).NewRegion() orelse return error.NoRegion;
    try testing.expect(base(gb).OrRectRegion(region, &.{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 2 }));
    try testing.expect(base(gb).OrRectRegion(region, &.{ .min_x = 5, .min_y = 0, .max_x = 7, .max_y = 2 }));
    const install = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRegion, .data = @intFromPtr(region) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &install);

    // A fill over everything lands only inside the region.
    base(gb).RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 6, 1));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 3, 0)); // the gap
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 0, 2)); // below it

    // A line across the gap is cut by it too - the same iterator, so it
    // needed no change of its own.
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &red);
    base(gb).Move(@ptrCast(rp), 0, 1);
    base(gb).Draw(@ptrCast(rp), 7, 1);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 1, 1));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 6, 1));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 3, 1));

    // Taking the region away again leaves the clip rectangle alone.
    const off = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRegion, .data = 0 }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &off);
    var held: usize = 1;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRegion, .data = @intFromPtr(&held) }, .{} };
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(@as(usize, 0), held);
    base(gb).RectFill(@ptrCast(rp), &.{ .min_x = 3, .min_y = 3, .max_x = 4, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 3, 3));

    base(gb).DisposeRegion(region);
    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

/// How many pixels of a surface are not black.
fn litCount(surface: *const rtg.Surface) u32 {
    var n: u32 = 0;
    var y: u32 = 0;
    while (y < surface.height) : (y += 1) {
        var x: u32 = 0;
        while (x < surface.width) : (x += 1) {
            if (pixelAt(surface, x, y) != 0) n += 1;
        }
    }
    return n;
}

test "pixels: written, read back, and clipped" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const rp = try onMemory(gb, &surface, &red);

    base(gb).WritePixel(@ptrCast(rp), 2, 1);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 2, 1));

    // Read gives the colour back, through the format and out again.
    var pen: graphics.Pen = 0;
    try testing.expect(base(gb).ReadPixel(@ptrCast(rp), 2, 1, &pen));
    try testing.expectEqual(graphics.penRGB(255, 0, 0), pen);

    // Outside the surface is false, and what was there is left alone.
    pen = 0x1234;
    try testing.expect(!base(gb).ReadPixel(@ptrCast(rp), 99, 1, &pen));
    try testing.expectEqual(@as(graphics.Pen, 0x1234), pen);

    // A clip stops a write but not a read: a clip says what may be
    // written, and putting back what was covered needs to read it.
    const clip = graphics.Rect{ .min_x = 4, .min_y = 0, .max_x = 8, .max_y = 4 };
    const narrow = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &narrow);
    base(gb).WritePixel(@ptrCast(rp), 0, 0);
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 0, 0));
    try testing.expect(base(gb).ReadPixel(@ptrCast(rp), 2, 1, &pen));
    try testing.expectEqual(graphics.penRGB(255, 0, 0), pen);

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "clip targets: one call, two surfaces, and window coordinates" {
    const gb = try setUp();
    defer kexec.deinit();

    // A screen, and somewhere to keep the part of a window that is covered.
    var screen_pixels: [16 * 8 * 2]u8 = @splat(0);
    var screen = rtg.Surface{
        .pixels = &screen_pixels,
        .width = 16,
        .height = 8,
        .pitch = 16 * 2,
        .size_bytes = screen_pixels.len,
        .format = .rgb565,
    };
    var kept_pixels: [8 * 4 * 2]u8 = @splat(0);
    var kept = rtg.Surface{
        .pixels = &kept_pixels,
        .width = 8,
        .height = 4,
        .pitch = 8 * 2,
        .size_bytes = kept_pixels.len,
        .format = .rgb565,
    };

    // A window 8 wide and 4 high, sitting at (8,2) on the screen, whose
    // right-hand half is covered by something in front of it. Its left
    // half goes to the screen and its right half is kept instead - and it
    // draws in its own coordinates either way, which is what the offsets
    // are for.
    var covered = graphics.ClipTarget{
        .rect = .{ .min_x = 4, .min_y = 0, .max_x = 8, .max_y = 4 },
        .surface = &kept,
        .dx = -4,
        .dy = 0,
    };
    var on_screen = graphics.ClipTarget{
        .rect = .{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 4 },
        .surface = &screen,
        .dx = 8,
        .dy = 2,
        .next = &covered,
    };

    const window = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&window) },
        .{ .tag = graphics.RPTAG_ClipTargets, .data = @intFromPtr(&on_screen) },
        .{},
    };
    const rp = try onMemory(gb, &screen, &tags);

    // One call, filling the whole window in its own coordinates.
    base(gb).RectFill(@ptrCast(rp), &window);

    // The visible half landed on the screen where the window sits.
    var y: u32 = 0;
    while (y < 8) : (y += 1) {
        var x: u32 = 0;
        while (x < 16) : (x += 1) {
            const inside = x >= 8 and x < 12 and y >= 2 and y < 6;
            const want: u16 = if (inside) 0xF800 else 0;
            try testing.expectEqual(want, pixelAt(&screen, x, y));
        }
    }
    // The covered half went to the other surface, at its own corner - and
    // nothing of it reached the screen, which is the whole point.
    y = 0;
    while (y < 4) : (y += 1) {
        var x: u32 = 0;
        while (x < 8) : (x += 1) {
            const want: u16 = if (x < 4) 0xF800 else 0;
            try testing.expectEqual(want, pixelAt(&kept, x, y));
        }
    }

    // A pixel written in window coordinates goes wherever that part of the
    // window is, and reading it back comes from the same place.
    const green = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 255, 0) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &green);
    base(gb).WritePixel(@ptrCast(rp), 6, 3);
    try testing.expectEqual(@as(u16, 0x07E0), pixelAt(&kept, 2, 3));
    base(gb).WritePixel(@ptrCast(rp), 1, 1);
    try testing.expectEqual(@as(u16, 0x07E0), pixelAt(&screen, 9, 3));

    var pen: graphics.Pen = 0;
    try testing.expect(base(gb).ReadPixel(@ptrCast(rp), 6, 3, &pen));
    try testing.expectEqual(graphics.penRGB(0, 255, 0), pen);

    // The point-at-a-time path the curves take finds its target the same
    // way: this circle crosses the join and both halves get some of it.
    const blue = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 0, 255) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &blue);
    base(gb).DrawCircle(@ptrCast(rp), 4, 2, 2);
    var on_left: u32 = 0;
    var on_right: u32 = 0;
    for (0..4) |ry| {
        for (0..4) |rx| {
            if (pixelAt(&screen, @intCast(rx + 8), @intCast(ry + 2)) == 0x001F) on_left += 1;
            if (pixelAt(&kept, @intCast(rx), @intCast(ry)) == 0x001F) on_right += 1;
        }
    }
    try testing.expect(on_left > 0);
    try testing.expect(on_right > 0);

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "runs and outlines: every edge once, and no corner twice" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onMemory(gb, &surface, &white);

    base(gb).DrawHLine(@ptrCast(rp), 1, 0, 3);
    try testing.expectEqual(@as(u32, 3), litCount(&surface));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 3, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 4, 0));

    base(gb).DrawVLine(@ptrCast(rp), 7, 1, 3);
    try testing.expectEqual(@as(u32, 6), litCount(&surface));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 7, 3));

    // A length of nothing draws nothing.
    base(gb).DrawHLine(@ptrCast(rp), 0, 0, 0);
    base(gb).DrawVLine(@ptrCast(rp), 0, 0, -5);
    try testing.expectEqual(@as(u32, 6), litCount(&surface));

    // An outline: 4x3 has 2*4 + 2*(3-2) = 10 pixels, and each exactly
    // once - which COMPLEMENT below depends on.
    @memset(&pixels, 0);
    base(gb).DrawRect(@ptrCast(rp), &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 3 });
    try testing.expectEqual(@as(u32, 10), litCount(&surface));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 1, 1)); // hollow

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "draw modes: JAM2 lays down both pens, COMPLEMENT undoes itself" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [16 * 4 * 2]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 16,
        .height = 4,
        .pitch = 32,
        .size_bytes = pixels.len,
        .format = .rgb565,
    };
    // Every other pixel drawn, foreground red, background blue.
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) },
        .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(0, 0, 255) },
        .{ .tag = graphics.RPTAG_LinePattern, .data = 0xAAAA },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;

    // JAM1: the clear bits draw nothing at all.
    base(gb).DrawHLine(rp, 0, 0, 8);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 1, 0));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 2, 0));

    // JAM2: the clear bits draw the background instead.
    const jam2 = [_]TagItem{
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM2 },
        .{ .tag = graphics.RPTAG_LinePattern, .data = 0xAAAA },
        .{},
    };
    base(gb).SetRPAttrs(rp, &jam2);
    base(gb).DrawHLine(rp, 0, 1, 8);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 0, 1));
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 1, 1));

    // INVERSVID swaps which bit means which pen.
    const inverse = [_]TagItem{
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM2 | graphics.DRMD_INVERSVID },
        .{ .tag = graphics.RPTAG_LinePattern, .data = 0xAAAA },
        .{},
    };
    base(gb).SetRPAttrs(rp, &inverse);
    base(gb).DrawHLine(rp, 0, 2, 8);
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 0, 2));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 1, 2));

    // COMPLEMENT: drawing the same thing twice puts the surface back, which
    // is the whole use of it.
    const complement = [_]TagItem{
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_COMPLEMENT },
        .{ .tag = graphics.RPTAG_LinePattern, .data = graphics.LINE_SOLID },
        .{},
    };
    base(gb).SetRPAttrs(rp, &complement);
    const before = litCount(&surface);
    base(gb).DrawRect(rp, &.{ .min_x = 0, .min_y = 0, .max_x = 6, .max_y = 4 });
    try testing.expect(litCount(&surface) != before);
    base(gb).SetRPAttrs(rp, &complement);
    base(gb).DrawRect(rp, &.{ .min_x = 0, .min_y = 0, .max_x = 6, .max_y = 4 });
    try testing.expectEqual(before, litCount(&surface));

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

test "curves: circles, ellipses, arcs and polygons" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [32 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 32,
        .height = 32,
        .pitch = 64,
        .size_bytes = pixels.len,
        .format = .rgb565,
    };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;

    // A circle passes through its four cardinal points and nowhere near
    // its middle.
    base(gb).DrawCircle(rp, 16, 16, 10);
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 26, 16));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 6, 16));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 16, 26));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 16, 16));

    // An ellipse reaches further one way than the other.
    @memset(&pixels, 0);
    base(gb).DrawEllipse(rp, 16, 16, 12, 5);
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 28, 16));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 16, 21));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 16, 26));

    // A quarter arc, 0 to 90, is up and to the right - and nowhere else.
    @memset(&pixels, 0);
    base(gb).DrawArc(rp, 16, 16, 10, 0, 90);
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 26, 16));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 16, 6));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 6, 16));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 16, 26));
    // An arc of nothing draws nothing.
    const lit = litCount(&surface);
    base(gb).DrawArc(rp, 16, 16, 10, 45, 45);
    try testing.expectEqual(lit, litCount(&surface));

    // A polygon, closed by repeating its first point, leaves the current
    // point where it started.
    @memset(&pixels, 0);
    const corners = [_]graphics.Point{
        .{ .x = 26, .y = 6 }, .{ .x = 26, .y = 26 }, .{ .x = 6, .y = 26 }, .{ .x = 6, .y = 6 },
    };
    base(gb).Move(rp, 6, 6);
    base(gb).DrawPoly(rp, corners.len, &corners);
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 16, 6));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 26, 16));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 16, 26));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 16, 16));
    var at: graphics.Point = .{};
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&at) }, .{} };
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(graphics.Point{ .x = 6, .y = 6 }, at);

    // Everything above is clipped like everything else.
    const clip = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 16, .max_y = 32 };
    const half = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} };
    base(gb).SetRPAttrs(rp, &half);
    @memset(&pixels, 0);
    base(gb).DrawCircle(rp, 16, 16, 10);
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 26, 16));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 6, 16));

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

test "curves are clipped to a region a piece at a time, and the walk is remembered" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 2]u8 = @splat(0);
    var surface = memorySurface(&pixels, .rgb565);
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const rp = try onMemory(gb, &surface, &red);

    // Two separate rectangles with a gap between them, so a curve crossing
    // the gap has to find its way back and forth between the pieces - and
    // the piece it last landed in is no help for the first point after a
    // crossing, which is what makes this worth testing.
    const region = base(gb).NewRegion().?;
    _ = base(gb).OrRectRegion(region, &.{ .min_x = 0, .min_y = 0, .max_x = 3, .max_y = 4 });
    _ = base(gb).OrRectRegion(region, &.{ .min_x = 5, .min_y = 0, .max_x = 8, .max_y = 4 });
    const clip = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRegion, .data = @intFromPtr(region) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &clip);

    base(gb).DrawCircle(@ptrCast(rp), 4, 2, 3);

    // Nothing in the gap, whatever the circle wanted.
    var y: u32 = 0;
    while (y < 4) : (y += 1) {
        try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 3, y));
        try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 4, y));
    }
    // And something in each of the two pieces, or the test proves nothing.
    var left: u32 = 0;
    var right: u32 = 0;
    y = 0;
    while (y < 4) : (y += 1) {
        var x: u32 = 0;
        while (x < 3) : (x += 1) {
            if (pixelAt(&surface, x, y) != 0) left += 1;
            if (pixelAt(&surface, x + 5, y) != 0) right += 1;
        }
    }
    try testing.expect(left > 0);
    try testing.expect(right > 0);

    // Taking the region off must take what was remembered of it with it,
    // or a point outside the old pieces would still be answered from one.
    const none = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRegion, .data = 0 }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &none);
    base(gb).WritePixel(@ptrCast(rp), 3, 1);
    try testing.expect(pixelAt(&surface, 3, 1) != 0);

    base(gb).DisposeRegion(region);
    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "areas: a filled shape, a hole in it, and room given back" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [32 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 32,
        .height = 32,
        .pitch = 64,
        .size_bytes = pixels.len,
        .format = .rgb565,
    };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;

    // Corners before InitArea have nowhere to go, and say so.
    try testing.expect(!base(gb).AreaMove(rp, 0, 0));
    var err: i32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&err) }, .{} };
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(graphics.GERR_NO_MEMORY, err);

    try testing.expect(base(gb).InitArea(rp, 512));
    // A corner with no shape begun is the caller's slip.
    try testing.expect(!base(gb).AreaDraw(rp, 1, 1));

    // A solid square.
    try testing.expect(base(gb).AreaMove(rp, 8, 8));
    try testing.expect(base(gb).AreaDraw(rp, 24, 8));
    try testing.expect(base(gb).AreaDraw(rp, 24, 24));
    try testing.expect(base(gb).AreaDraw(rp, 8, 24));
    try testing.expect(base(gb).AreaEnd(rp));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 16, 16));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 9, 9));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 4, 16));

    // The same square with a circle inside it: even-odd makes the circle a
    // hole, with nothing said about which way round either was wound.
    @memset(&pixels, 0);
    try testing.expect(base(gb).AreaMove(rp, 6, 6));
    try testing.expect(base(gb).AreaDraw(rp, 26, 6));
    try testing.expect(base(gb).AreaDraw(rp, 26, 26));
    try testing.expect(base(gb).AreaDraw(rp, 6, 26));
    try testing.expect(base(gb).AreaCircle(rp, 16, 16, 6));
    try testing.expect(base(gb).AreaEnd(rp));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 16, 16)); // the hole
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 8, 8)); // the corner

    // A filled ellipse reaches further one way than the other.
    @memset(&pixels, 0);
    try testing.expect(base(gb).AreaEllipse(rp, 16, 16, 12, 4));
    try testing.expect(base(gb).AreaEnd(rp));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 16, 16));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 26, 16));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 16, 26));

    // A wedge from 0 to 90 is up and to the right of the middle.
    @memset(&pixels, 0);
    try testing.expect(base(gb).AreaArc(rp, 16, 16, 10, 0, 90));
    try testing.expect(base(gb).AreaEnd(rp));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 20, 12));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 12, 20));

    // Nothing collected fills nothing, and is not a failure.
    try testing.expect(base(gb).AreaEnd(rp));

    // Filling is clipped like everything else.
    @memset(&pixels, 0);
    const clip = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 16, .max_y = 32 };
    const half = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} };
    base(gb).SetRPAttrs(rp, &half);
    try testing.expect(base(gb).AreaMove(rp, 4, 4));
    try testing.expect(base(gb).AreaDraw(rp, 28, 4));
    try testing.expect(base(gb).AreaDraw(rp, 28, 28));
    try testing.expect(base(gb).AreaDraw(rp, 4, 28));
    try testing.expect(base(gb).AreaEnd(rp));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 10, 16));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 20, 16));

    // Room runs out rather than being overrun.
    try testing.expect(base(gb).InitArea(rp, 4));
    try testing.expect(base(gb).AreaMove(rp, 0, 0));
    try testing.expect(base(gb).AreaDraw(rp, 1, 0));
    try testing.expect(base(gb).AreaDraw(rp, 1, 1));
    try testing.expect(base(gb).AreaDraw(rp, 0, 1));
    try testing.expect(!base(gb).AreaDraw(rp, 0, 2));
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(graphics.GERR_BAD_SIZE, err);

    // 0 gives the room back, and the RastPort takes whatever is left with
    // it - which expectNoLeaks is what checks.
    try testing.expect(base(gb).InitArea(rp, 0));
    try testing.expect(base(gb).InitArea(rp, 16));
    try testing.expect(base(gb).AreaMove(rp, 0, 0));

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

test "areas: smooth edges on a slant, the same box as the hard fill, holes, the clip and a fill style" {
    const gb = try setUp();
    defer kexec.deinit();

    const size = 24;
    var pixels: [size * size * 4]u8 = @splat(0);
    var hard: [size * size * 4]u8 = undefined;
    var surface = sizedSurface(&pixels, .bgra32, size, size);
    const white = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) }, .{} };
    const rp = try onMemory(gb, &surface, &white);
    try testing.expect(base(gb).InitArea(@ptrCast(rp), 64));
    const smooth = [_]TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = 1 }, .{} };
    const at = struct {
        fn grey(px: []const u8, x: usize, y: usize) u8 {
            return px[(y * size + x) * 4];
        }
        fn between(px: []const u8) bool {
            for (0..size) |x| for (0..size) |y| {
                const g = grey(px, x, y);
                if (g != 0 and g != 255) return true;
            };
            return false;
        }
        fn shape(g: *interface.GraphicsBase, r: *rastport.RastPort, corners: []const [2]i32) !void {
            try testing.expect(g.AreaMove(@ptrCast(r), corners[0][0], corners[0][1]));
            for (corners[1..]) |c| try testing.expect(g.AreaDraw(@ptrCast(r), c[0], c[1]));
        }
    };
    const square = [_][2]i32{ .{ 4, 4 }, .{ 19, 4 }, .{ 19, 19 }, .{ 4, 19 } };
    const triangle = [_][2]i32{ .{ 2, 2 }, .{ 22, 2 }, .{ 2, 22 } };

    // A square has no slant: smooth, it is the hard one to the pixel - up
    // to and including the column of its right corners, short of the row
    // of its bottom ones.
    try at.shape(base(gb), rp, &square);
    try testing.expect(base(gb).AreaEnd(@ptrCast(rp)));
    hard = pixels;
    base(gb).SetRPAttrs(@ptrCast(rp), &smooth);
    @memset(&pixels, 0);
    try at.shape(base(gb), rp, &square);
    try testing.expect(base(gb).AreaEnd(@ptrCast(rp)));
    try testing.expectEqualSlices(u8, &hard, &pixels);
    try testing.expectEqual(@as(u8, 255), at.grey(&pixels, 19, 18));
    try testing.expectEqual(@as(u8, 0), at.grey(&pixels, 19, 19));
    try testing.expectEqual(@as(u8, 0), at.grey(&pixels, 20, 10));

    // A triangle's slant lands part-way. Its rows reach a column past the
    // slant, as the hard fill's do: 220 pixels' worth in all, a little
    // over or under by where the samples fall.
    @memset(&pixels, 0);
    try at.shape(base(gb), rp, &triangle);
    try testing.expect(base(gb).AreaEnd(@ptrCast(rp)));
    try testing.expectEqual(@as(u8, 255), at.grey(&pixels, 5, 5));
    try testing.expectEqual(@as(u8, 0), at.grey(&pixels, 21, 21));
    try testing.expect(at.between(&pixels));
    var total: u32 = 0;
    for (0..size) |x| for (0..size) |y| {
        total += at.grey(&pixels, x, y);
    };
    try testing.expect(total >= 215 * 255 and total <= 225 * 255);

    // A slanted hole in a square: nothing in the middle, solid at the
    // corners, and the hole's edge part-way.
    @memset(&pixels, 0);
    try at.shape(base(gb), rp, &.{ .{ 2, 2 }, .{ 21, 2 }, .{ 21, 21 }, .{ 2, 21 } });
    try at.shape(base(gb), rp, &.{ .{ 11, 5 }, .{ 17, 11 }, .{ 11, 17 }, .{ 5, 11 } });
    try testing.expect(base(gb).AreaEnd(@ptrCast(rp)));
    try testing.expectEqual(@as(u8, 0), at.grey(&pixels, 11, 11));
    try testing.expectEqual(@as(u8, 255), at.grey(&pixels, 3, 3));
    try testing.expect(at.between(&pixels));

    // A fill style colours the edge too: the slant's pixel on a row is
    // the row's colour, laid over by its part. Black at the top to white
    // at the bottom, undithered, so every pixel of a row is one colour.
    @memset(&pixels, 0);
    var fill = graphics.FillStyle{ .flags = graphics.FILLF_NODITHER };
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = @intFromPtr(&fill) }, .{} });
    try at.shape(base(gb), rp, &triangle);
    try testing.expect(base(gb).AreaEnd(@ptrCast(rp)));
    const row = at.grey(&pixels, 3, 19);
    try testing.expect(row > at.grey(&pixels, 3, 4));
    try testing.expect(at.grey(&pixels, 5, 19) > 0 and at.grey(&pixels, 5, 19) < row);
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_FillStyle, .data = 0 }, .{} });

    // The clip holds, edge pixels and runs alike.
    @memset(&pixels, 0);
    const clip = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = size };
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} });
    try at.shape(base(gb), rp, &triangle);
    try testing.expect(base(gb).AreaEnd(@ptrCast(rp)));
    try testing.expectEqual(@as(u8, 255), at.grey(&pixels, 6, 4));
    for (8..size) |x| for (0..size) |y| try testing.expectEqual(@as(u8, 0), at.grey(&pixels, x, y));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "fonts: two Pospaz in the ROM, told apart by height" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 16 * 2]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 64,
        .height = 16,
        .pitch = 128,
        .size_bytes = pixels.len,
        .format = .rgb565,
    };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(0, 0, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;

    // No font is not an error: nothing is drawn and the width is 0.
    try testing.expectEqual(@as(i32, 0), base(gb).TextLength(rp, "abc", 3));
    base(gb).Move(rp, 0, 8);
    base(gb).Text(rp, "abc", 3);
    try testing.expectEqual(@as(u32, 0), litCount(&surface));

    // A name that is not there is null, and so is no height at all.
    try testing.expect(base(gb).OpenFont(&.{ .name = "nosuch.font", .y_size = 8 }) == null);
    try testing.expect(base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 0 }) == null);

    const font = base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 8 }) orelse return error.NoFont;
    const use = [_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) }, .{} };
    base(gb).SetRPAttrs(rp, &use);

    var height: u32 = 0;
    var width: u32 = 0;
    var baseline: u32 = 0;
    const ask = [_]TagItem{
        .{ .tag = graphics.RPTAG_FontHeight, .data = @intFromPtr(&height) },
        .{ .tag = graphics.RPTAG_FontWidth, .data = @intFromPtr(&width) },
        .{ .tag = graphics.RPTAG_FontBaseline, .data = @intFromPtr(&baseline) },
        .{},
    };
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(@as(u32, 8), height);
    try testing.expectEqual(@as(u32, 8), width);
    try testing.expectEqual(@as(u32, 6), baseline);
    try testing.expectEqual(@as(i32, 24), base(gb).TextLength(rp, "abc", 3));

    // Pospaz 16 is Pospaz 8 twice as tall: the same columns, every row
    // drawn twice.
    const sixteen = base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 16 }) orelse return error.NoFont;
    const use16 = [_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(sixteen) }, .{} };
    base(gb).SetRPAttrs(rp, &use16);
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(@as(u32, 16), height);
    try testing.expectEqual(@as(u32, 8), width);
    try testing.expectEqual(@as(u32, 13), baseline);
    const eight_image = @as(*fonts.TextFont, @ptrCast(@alignCast(font))).image;
    const sixteen_image = @as(*fonts.TextFont, @ptrCast(@alignCast(sixteen))).image;
    const eight_a = fontimage.glyphFor(gb.unicode_base, eight_image, 'A');
    const sixteen_a = fontimage.glyphFor(gb.unicode_base, sixteen_image, 'A');
    try testing.expectEqual(eight_a.width, sixteen_a.width);
    try testing.expectEqual(eight_a.left, sixteen_a.left);
    try testing.expectEqual(2 * eight_a.rows, sixteen_a.rows);
    try testing.expectEqual(2 * eight_a.top, sixteen_a.top);
    const eight_rows = fontimage.pixelsOf(eight_image, eight_a);
    const sixteen_rows = fontimage.pixelsOf(sixteen_image, sixteen_a);
    for (0..eight_a.rows) |row| {
        try testing.expectEqual(eight_rows[row], sixteen_rows[2 * row]);
        try testing.expectEqual(eight_rows[row], sixteen_rows[2 * row + 1]);
    }
    // A code the font has no glyph for is drawn as the default, the box
    // under MISSING: a control, a C1 code, a character of a script the
    // font does not have. The extras of code page 1252 are its own, in
    // both sizes; a letter with marks it lacks is drawn as the first
    // letter down its chain of base letters that it has.
    const box = fontimage.find(eight_image, fontimage.MISSING).?;
    try testing.expectEqual(eight_image.default_char, fontimage.MISSING);
    for ([_]u32{ 7, 0x85, 0x9F, 0x3042, 0xFFFD, 0x1F600 }) |code| try testing.expectEqual(box, fontimage.glyphFor(gb.unicode_base, eight_image, code));
    for ([_]u32{ 0x0152, 0x0153, 0x0160, 0x0161, 0x0178, 0x017D, 0x017E, 0x0192, 0x02C6, 0x02DC, 0x2013, 0x2014, 0x2018, 0x2019, 0x201A, 0x201C, 0x201D, 0x201E, 0x2020, 0x2021, 0x2022, 0x2026, 0x2030, 0x2039, 0x203A, 0x20AC, 0x2122 }) |code| {
        try testing.expect(fontimage.find(eight_image, code) != null);
        try testing.expect(fontimage.find(sixteen_image, code) != null);
    }
    try testing.expectEqual(fontimage.find(eight_image, 'A').?, fontimage.glyphFor(gb.unicode_base, eight_image, 0x0100)); // Ā
    try testing.expectEqual(fontimage.find(eight_image, 'h').?, fontimage.glyphFor(gb.unicode_base, eight_image, 0x0127)); // ħ
    try testing.expectEqual(fontimage.find(eight_image, 0xC5).?, fontimage.glyphFor(gb.unicode_base, eight_image, 0x01FA)); // Ǻ as Å
    try testing.expectEqual(fontimage.find(eight_image, 'a').?, fontimage.glyphFor(gb.unicode_base, eight_image, 0x1EAD)); // ậ as ạ, then a
    try testing.expectEqual(box, fontimage.glyphFor(gb.unicode_base, eight_image, 0x03B1)); // α: no Greek here
    // UTF-8: a character is one glyph, whatever its bytes; a byte that
    // is no UTF-8 is U+FFFD, which this font draws as its box.
    base(gb).SetRPAttrs(rp, &use);
    try testing.expectEqual(@as(i32, 16), base(gb).TextLength(rp, "\xC4\x80\xE2\x82\xAC", 5)); // Ā€
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "\xF0\x9F\x98\x80", 4)); // an emoji, the box
    try testing.expectEqual(@as(i32, 24), base(gb).TextLength(rp, "M\xFCl", 3)); // Mül in Latin-1: M, the box, l
    // A letter and a mark that make one character are that character:
    // the font's own é, and for an Ā it lacks its A - one glyph each,
    // where the mark by itself would be the box. A letter with two
    // marks is made a mark at a time; two that make nothing stay two.
    const unicode = @import("unicode_tables");
    try testing.expectEqual(@as(?u32, 0xE9), unicode.compose('e', 0x301));
    try testing.expectEqual(@as(?u32, 0x1EBF), unicode.compose(unicode.compose('e', 0x302).?, 0x301));
    try testing.expectEqual(@as(?u32, 0x304C), unicode.compose(0x304B, 0x3099)); // か and its voicing mark
    try testing.expectEqual(@as(?u32, null), unicode.compose('e', 'x'));
    try testing.expectEqual(@as(?u32, null), unicode.compose('x', 0x301));
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "e\u{301}", 3));
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "A\u{304}", 3));
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "e\u{302}\u{301}", 5));
    try testing.expectEqual(@as(i32, 16), base(gb).TextLength(rp, "x\u{301}", 3)); // no such letter: x and the box
    // What fits is whole letters, from either end; a place inside one
    // is behind it.
    var fitted: graphics.TextExtent = .{};
    try testing.expectEqual(@as(u32, 1), base(gb).TextFit(rp, "ae\u{301}", 4, &fitted, null, graphics.TEXT_FORWARD, 8, 0));
    try testing.expectEqual(@as(u32, 4), base(gb).TextFit(rp, "ae\u{301}", 4, &fitted, null, graphics.TEXT_FORWARD, 16, 0));
    // Backward the string is given by its last byte.
    const marked_last: [*]const u8 = "ae\u{301}";
    const marked_first: [*]const u8 = "e\u{301}a";
    try testing.expectEqual(@as(u32, 3), base(gb).TextFit(rp, marked_last + 3, 4, &fitted, null, graphics.TEXT_BACKWARD, 8, 0));
    try testing.expectEqual(@as(u32, 1), base(gb).TextFit(rp, marked_first + 3, 4, &fitted, null, graphics.TEXT_BACKWARD, 8, 0));
    try testing.expectEqual(@as(u32, 4), base(gb).TextFit(rp, marked_first + 3, 4, &fitted, null, graphics.TEXT_BACKWARD, 16, 0));
    try testing.expectEqual(@as(i32, 8), base(gb).TextOffsetToX(rp, "e\u{301}a", 4, 3));
    try testing.expectEqual(@as(u32, 3), base(gb).TextXToOffset(rp, "e\u{301}a", 4, 9));
    // A height that is not there gets the nearest, and a shorter font
    // before a taller one: 12 is 8, 15 is 16.
    for ([_]u16{ 9, 10, 11, 12 }) |rows| {
        const near = base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = rows }).?;
        try testing.expectEqual(font, near);
        base(gb).CloseFont(near);
    }
    const fifteen = base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 15 }).?;
    try testing.expectEqual(sixteen, fifteen);
    base(gb).CloseFont(fifteen);
    base(gb).CloseFont(sixteen);
    base(gb).CloseFont(null);

    base(gb).SetRPAttrs(rp, &use);
    base(gb).FreeRastPort(rp);
    base(gb).CloseFont(font);
    try tearDown(gb);
}

test "text: ink, paper, styles and the baseline" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 16 * 2]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 64,
        .height = 16,
        .pitch = 128,
        .size_bytes = pixels.len,
        .format = .rgb565,
    };
    const font = base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 8 }) orelse return error.NoFont;
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(0, 0, 255) },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;

    // JAM1: ink only, and the point ends past the last letter.
    base(gb).Move(rp, 0, 6);
    base(gb).Text(rp, "A", 1);
    const inked = litCount(&surface);
    try testing.expect(inked > 0);
    var at: graphics.Point = .{};
    const where = [_]TagItem{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&at) }, .{} };
    base(gb).GetRPAttrs(rp, &where);
    try testing.expectEqual(@as(i32, 8), at.x);
    // The point is the baseline, so the glyph sits above it: row 6 is the
    // baseline and nothing is drawn below the font's last row.
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 0, 8));

    // JAM2: the paper goes down too, so every pixel of the cell is
    // covered - which is what makes text over a picture readable.
    @memset(&pixels, 0);
    const jam2 = [_]TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM2 }, .{} };
    base(gb).SetRPAttrs(rp, &jam2);
    base(gb).Move(rp, 0, 6);
    base(gb).Text(rp, "A", 1);
    try testing.expectEqual(@as(u32, 64), litCount(&surface)); // 8 by 8, all of it
    try testing.expect(pixelAt(&surface, 0, 0) == 0x001F or pixelAt(&surface, 0, 0) == 0xFFFF);

    // Bold widens by one and draws more.
    @memset(&pixels, 0);
    const plain = [_]TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} };
    base(gb).SetRPAttrs(rp, &plain);
    base(gb).Move(rp, 0, 6);
    base(gb).Text(rp, "A", 1);
    const thin = litCount(&surface);
    @memset(&pixels, 0);
    const bold = [_]TagItem{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FSF_BOLD }, .{} };
    base(gb).SetRPAttrs(rp, &bold);
    try testing.expectEqual(@as(i32, 9), base(gb).TextLength(rp, "A", 1));
    base(gb).Move(rp, 0, 6);
    base(gb).Text(rp, "A", 1);
    try testing.expect(litCount(&surface) > thin);

    // Underlined puts a run along the bottom of the whole string.
    @memset(&pixels, 0);
    const under = [_]TagItem{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FSF_UNDERLINED }, .{} };
    base(gb).SetRPAttrs(rp, &under);
    base(gb).Move(rp, 0, 6);
    base(gb).Text(rp, "AB", 2);
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 0, 7));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 15, 7));

    // And text is clipped like everything else.
    @memset(&pixels, 0);
    const plain2 = [_]TagItem{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FS_NORMAL }, .{} };
    base(gb).SetRPAttrs(rp, &plain2);
    const clip = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 16 };
    const narrow = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} };
    base(gb).SetRPAttrs(rp, &narrow);
    base(gb).Move(rp, 0, 6);
    base(gb).Text(rp, "AAAA", 4);
    var x: u32 = 8;
    while (x < 32) : (x += 1) {
        var y: u32 = 0;
        while (y < 8) : (y += 1) try testing.expectEqual(@as(u16, 0), pixelAt(&surface, x, y));
    }

    base(gb).FreeRastPort(rp);
    base(gb).CloseFont(font);
    try tearDown(gb);
}

test "blits: a template stencilled, a pattern tiled, a mask letting through" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [16 * 8 * 2]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 16,
        .height = 8,
        .pitch = 32,
        .size_bytes = pixels.len,
        .format = .rgb565,
    };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(0, 0, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;

    // A 4x4 shape: the left half of each row set.
    const shape = [_]u8{ 0xF0, 0xF0, 0xF0, 0xF0 };

    // JAM1: the clear half is left alone.
    base(gb).BltTemplate(@ptrCast(rp), &shape, 1, 0, 0, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 3, 3));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 4, 0));

    // JAM2: the clear half takes the background pen.
    @memset(&pixels, 0);
    const jam2 = [_]TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM2 }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &jam2);
    base(gb).BltTemplate(@ptrCast(rp), &shape, 1, 0, 0, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 4, 0));

    // A clipped template is cut, not slid: the part that lands is the part
    // of the shape that belongs there.
    @memset(&pixels, 0);
    const jam1 = [_]TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &jam1);
    const clip = graphics.Rect{ .min_x = 2, .min_y = 0, .max_x = 16, .max_y = 8 };
    const narrow = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &narrow);
    base(gb).BltTemplate(@ptrCast(rp), &shape, 1, 0, 0, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 1, 0)); // clipped away
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 2, 0)); // still shape
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 4, 0)); // still clear half

    // A pattern is anchored to the surface, so two rectangles of it line
    // up where they meet rather than each starting afresh.
    @memset(&pixels, 0);
    const all = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 16, .max_y = 8 };
    const wide = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&all) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &wide);
    // A 2x2 checker: one pixel of each row set, alternating.
    const tile = [_]u8{ 0x80, 0x40 };
    base(gb).BltPattern(@ptrCast(rp), &tile, 1, 2, 2, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });
    base(gb).BltPattern(@ptrCast(rp), &tile, 1, 2, 2, &.{ .min_x = 8, .min_y = 0, .max_x = 16, .max_y = 4 });
    // The same phase either side of the join, because both are measured
    // from the surface and not from their own rectangle.
    try testing.expectEqual(pixelAt(&surface, 0, 0), pixelAt(&surface, 8, 0));
    try testing.expectEqual(pixelAt(&surface, 1, 0), pixelAt(&surface, 9, 0));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 1, 0));
    // A tile of no size is refused rather than dividing by it.
    base(gb).BltPattern(@ptrCast(rp), &tile, 1, 0, 2, &all);
    var err: i32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&err) }, .{} };
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_BAD_SIZE, err);

    // A masked blit lets through only what the mask covers.
    @memset(&pixels, 0);
    var from_pixels: [16 * 8 * 2]u8 = @splat(0);
    var from = rtg.Surface{
        .pixels = &from_pixels,
        .width = 16,
        .height = 8,
        .pitch = 32,
        .size_bytes = from_pixels.len,
        .format = .rgb565,
    };
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const src = try onMemory(gb, &from, &red);
    base(gb).RectFill(@ptrCast(src), &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });

    base(gb).BltMaskRastPort(@ptrCast(src), @ptrCast(rp), &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 }, 0, 0, &shape, 1);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 4, 0)); // the mask said no

    base(gb).FreeRastPort(@ptrCast(src));
    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

test "bitmap blits: no state on the source side, and a stretch" {
    const gb = try setUp();
    defer kexec.deinit();

    var from_pixels: [8 * 4 * 2]u8 = @splat(0);
    var from = memorySurface(&from_pixels, .rgb565);
    var to_pixels: [16 * 8 * 2]u8 = @splat(0);
    var to = rtg.Surface{
        .pixels = &to_pixels,
        .width = 16,
        .height = 8,
        .pitch = 32,
        .size_bytes = to_pixels.len,
        .format = .rgb565,
    };

    // Paint the source through a RastPort, then move it with none - the
    // source of a blit has no drawing state, which is the point of these.
    const red = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 0, 0) }, .{} };
    const painter = try onMemory(gb, &from, &red);
    base(gb).RectFill(@ptrCast(painter), &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 2 });
    base(gb).FreeRastPort(@ptrCast(painter));

    // Surface to surface: no clip, no mode, nothing handed on.
    try testing.expectEqual(graphics.GERR_OK, base(gb).BltBitMap(&from, 0, 0, &to, 2, 1, 4, 2));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&to, 2, 1));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&to, 5, 2));
    try testing.expectEqual(@as(u16, 0), pixelAt(&to, 6, 1));
    // What falls off the far side is simply not moved.
    try testing.expectEqual(graphics.GERR_OK, base(gb).BltBitMap(&from, 0, 0, &to, 14, 6, 4, 2));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&to, 15, 6));
    // Two formats are refused, and say so: there is no RastPort to ask.
    var other_pixels: [8 * 4 * 4]u8 = @splat(0);
    var other = memorySurface(&other_pixels, .bgra32);
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, base(gb).BltBitMap(&other, 0, 0, &to, 0, 0, 2, 2));

    // Into a RastPort: the clip decides what lands.
    @memset(&to_pixels, 0);
    const clip = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 8 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&to) },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    base(gb).BltBitMapRastPort(&from, 0, 0, rp, 2, 0, 4, 2);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&to, 3, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&to, 4, 0)); // clipped

    // A format it would have to convert is refused rather than half done.
    var wide_pixels: [8 * 4 * 4]u8 = @splat(0);
    var wide = memorySurface(&wide_pixels, .bgra32);
    base(gb).BltBitMapRastPort(&wide, 0, 0, rp, 0, 0, 2, 2);
    var err: i32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&err) }, .{} };
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, err);

    // Through a mask: only what it covers.
    @memset(&to_pixels, 0);
    const all = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 16, .max_y = 8 };
    const open = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&all) }, .{} };
    base(gb).SetRPAttrs(rp, &open);
    const mask = [_]u8{ 0xC0, 0xC0 }; // the left two columns of each row
    base(gb).BltMaskBitMapRastPort(&from, 0, 0, rp, 0, 0, 4, 2, &mask, 1);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&to, 0, 0));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&to, 1, 1));
    try testing.expectEqual(@as(u16, 0), pixelAt(&to, 2, 0)); // the mask said no

    // Stretched: a 4x2 patch fills 8x4, so each source pixel covers four.
    @memset(&to_pixels, 0);
    base(gb).BitMapScale(&from, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 2 }, rp, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&to, 0, 0));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&to, 7, 3));
    try testing.expectEqual(@as(u16, 0), pixelAt(&to, 8, 0));
    // An empty rectangle either way is refused rather than divided by.
    base(gb).BitMapScale(&from, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 2 }, rp, &.{ .min_x = 0, .min_y = 0, .max_x = 0, .max_y = 4 });
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(graphics.GERR_BAD_SIZE, err);

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

test "measuring text: the room it takes, and how much of it fits" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 16 * 2]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 64,
        .height = 16,
        .pitch = 128,
        .size_bytes = pixels.len,
        .format = .rgb565,
    };
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;

    // With no font there is no room and nothing fits - and it says so,
    // because drawing nothing when asked to draw is a failure and not an
    // answer. Opening a font does not put it on a RastPort.
    var room: graphics.TextExtent = .{ .width = 99, .height = 99 };
    base(gb).TextExtent(rp, "abc", 3, &room);
    try testing.expectEqual(@as(i32, 0), room.width);
    var why: i32 = 0;
    const ask_why = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&why) }, .{} };
    base(gb).GetRPAttrs(rp, &ask_why);
    try testing.expectEqual(graphics.GERR_NO_FONT, why);
    base(gb).Move(rp, 0, 8);
    base(gb).Text(rp, "abc", 3);
    base(gb).GetRPAttrs(rp, &ask_why);
    try testing.expectEqual(graphics.GERR_NO_FONT, why);
    try testing.expectEqualStrings("the RastPort has no font set", std.mem.span(base(gb).GraphicsErrorText(why)));
    try testing.expectEqual(@as(u32, 0), base(gb).TextFit(rp, "abc", 3, &room, null, graphics.TEXT_FORWARD, 100, 100));

    const font = base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 8 }) orelse return error.NoFont;
    const use = [_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) }, .{} };
    base(gb).SetRPAttrs(rp, &use);

    base(gb).TextExtent(rp, "abcd", 4, &room);
    try testing.expectEqual(@as(i32, 32), room.width);
    try testing.expectEqual(@as(i32, 8), room.height);
    // Relative to the point: up by the baseline, down by the rest, and
    // half-open so the height is a subtraction.
    try testing.expectEqual(@as(i32, -6), room.extent.min_y);
    try testing.expectEqual(@as(i32, 2), room.extent.max_y);
    try testing.expectEqual(room.height, room.extent.max_y - room.extent.min_y);
    try testing.expectEqual(room.width, room.extent.max_x - room.extent.min_x);
    // The same number TextLength gives, because they measure one thing.
    try testing.expectEqual(base(gb).TextLength(rp, "abcd", 4), room.width);

    // Room for two and a half characters fits two, and says how wide they
    // are rather than how wide the room was.
    try testing.expectEqual(@as(u32, 2), base(gb).TextFit(rp, "abcd", 4, &room, null, graphics.TEXT_FORWARD, 20, 0));
    try testing.expectEqual(@as(i32, 16), room.width);
    // Room for all of it fits all of it and no more.
    try testing.expectEqual(@as(u32, 4), base(gb).TextFit(rp, "abcd", 4, &room, null, graphics.TEXT_FORWARD, 1000, 0));
    // A font taller than the room fits nothing: half a letter is not a
    // letter that fits.
    try testing.expectEqual(@as(u32, 0), base(gb).TextFit(rp, "abcd", 4, &room, null, graphics.TEXT_FORWARD, 1000, 4));
    try testing.expectEqual(@as(i32, 0), room.width);

    // A box to fit inside, and a width given outright that narrows it.
    const box = graphics.TextExtent{ .width = 24, .height = 16 };
    try testing.expectEqual(@as(u32, 3), base(gb).TextFit(rp, "abcd", 4, &room, &box, graphics.TEXT_FORWARD, 0, 0));
    try testing.expectEqual(@as(u32, 1), base(gb).TextFit(rp, "abcd", 4, &room, &box, graphics.TEXT_FORWARD, 8, 0));

    // A taller font needs a taller box for the same string.
    const low_box = graphics.TextExtent{ .width = 24, .height = 12 };
    try testing.expectEqual(@as(u32, 3), base(gb).TextFit(rp, "abcd", 4, &room, &low_box, graphics.TEXT_FORWARD, 0, 0));
    const sixteen = base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 16 }) orelse return error.NoFont;
    const use16 = [_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(sixteen) }, .{} };
    base(gb).SetRPAttrs(rp, &use16);
    try testing.expectEqual(@as(u32, 0), base(gb).TextFit(rp, "abcd", 4, &room, &low_box, graphics.TEXT_FORWARD, 0, 0));
    try testing.expectEqual(@as(u32, 3), base(gb).TextFit(rp, "abcd", 4, &room, &box, graphics.TEXT_FORWARD, 0, 0));

    base(gb).CloseFont(sixteen);
    base(gb).FreeRastPort(rp);
    base(gb).CloseFont(font);
    try tearDown(gb);
}

test "revision 58: letter and word spacing in 64ths of a pixel, after each cluster and each word separator" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [128 * 8 * 2]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 128,
        .height = 8,
        .pitch = 256,
        .size_bytes = pixels.len,
        .format = .rgb565,
    };
    var apart: [128 * 8 * 2]u8 = @splat(0);
    var apart_surface = surface;
    apart_surface.pixels = &apart;
    const font = base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 8 }) orelse return error.NoFont;
    // Two pixels after each letter, from birth.
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = 2 * 64 },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    const plain_tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&apart_surface) },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) },
        .{},
    };
    const plain = base(gb).CreateRastPortTagList(&plain_tags) orelse return error.NoRastPort;

    var letter: i32 = 0;
    var word: i32 = 99;
    const ask = [_]TagItem{
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = @intFromPtr(&letter) },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = @intFromPtr(&word) },
        .{},
    };
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(@as(i32, 128), letter);
    try testing.expectEqual(@as(i32, 0), word);

    // After the last letter too; measured as it is drawn.
    try testing.expectEqual(@as(i32, 30), base(gb).TextLength(rp, "abc", 3));
    var room: graphics.TextExtent = .{};
    base(gb).TextExtent(rp, "abc", 3, &room);
    try testing.expectEqual(@as(i32, 30), room.width);
    // A place is past the spacing of the letters before it, and a
    // column is the place nearest it.
    try testing.expectEqual(@as(i32, 20), base(gb).TextOffsetToX(rp, "abc", 3, 2));
    try testing.expectEqual(@as(u32, 2), base(gb).TextXToOffset(rp, "abc", 3, 19));
    try testing.expectEqual(@as(u32, 1), base(gb).TextXToOffset(rp, "abc", 3, 14));
    // What fits counts it.
    try testing.expectEqual(@as(u32, 2), base(gb).TextFit(rp, "abcd", 4, &room, null, graphics.TEXT_FORWARD, 29, 0));
    try testing.expectEqual(@as(i32, 20), room.width);
    // Drawn: each letter where it would stand drawn by itself, and the
    // point past the last one's spacing.
    base(gb).Move(rp, 0, 6);
    base(gb).Text(rp, "ab", 2);
    var point: graphics.Point = .{};
    base(gb).GetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&point) }, .{} });
    try testing.expectEqual(@as(i32, 20), point.x);
    base(gb).Move(plain, 0, 6);
    base(gb).Text(plain, "a", 1);
    base(gb).Move(plain, 10, 6);
    base(gb).Text(plain, "b", 1);
    try testing.expectEqualSlices(u8, &apart, &pixels);

    // Word spacing: after a space as well, and only there.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_LetterSpacing, .data = 0 }, .{ .tag = graphics.RPTAG_WordSpacing, .data = 4 * 64 }, .{} });
    try testing.expectEqual(@as(i32, 3 * 8 + 4), base(gb).TextLength(rp, "a b", 3));
    try testing.expectEqual(@as(i32, 3 * 8), base(gb).TextLength(rp, "a-b", 3));
    try testing.expectEqual(@as(i32, 8 + 8 + 4), base(gb).TextOffsetToX(rp, "a b", 3, 2));
    // Half a pixel after each letter: a whole one after every second.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_LetterSpacing, .data = 32 }, .{ .tag = graphics.RPTAG_WordSpacing, .data = 0 }, .{} });
    try testing.expectEqual(@as(i32, 32 + 2), base(gb).TextLength(rp, "aaaa", 4));
    try testing.expectEqual(@as(i32, 8 + 1), base(gb).TextOffsetToX(rp, "aaaa", 4, 1));
    try testing.expectEqual(@as(i32, 16 + 1), base(gb).TextOffsetToX(rp, "aaaa", 4, 2));
    try testing.expectEqual(@as(i32, 24 + 2), base(gb).TextOffsetToX(rp, "aaaa", 4, 3));
    // Less than 0 draws them closer.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_LetterSpacing, .data = @as(u32, @bitCast(@as(i32, -64))) }, .{} });
    try testing.expectEqual(@as(i32, 3 * 7), base(gb).TextLength(rp, "abc", 3));
    // A letter with its mark is one cluster, spaced once.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_LetterSpacing, .data = 2 * 64 }, .{} });
    try testing.expectEqual(@as(i32, 8 + 2), base(gb).TextLength(rp, "e\u{301}", 3));

    base(gb).FreeRastPort(plain);
    base(gb).FreeRastPort(rp);
    base(gb).CloseFont(font);
    try tearDown(gb);
}

/// How many pixels of a surface are exactly this colour.
fn countOf(surface: *const rtg.Surface, colour: u16) u32 {
    var n: u32 = 0;
    var y: u32 = 0;
    while (y < surface.height) : (y += 1) {
        var x: u32 = 0;
        while (x < surface.width) : (x += 1) {
            if (pixelAt(surface, x, y) == colour) n += 1;
        }
    }
    return n;
}

test "text is assembled before it is drawn, so a lean is not erased" {
    const gb = try setUp();
    defer kexec.deinit();

    const font = base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 8 }) orelse return error.NoFont;
    var one: [64 * 16 * 2]u8 = @splat(0);
    var two: [64 * 16 * 2]u8 = @splat(0);
    var plain = rtg.Surface{ .pixels = &one, .width = 64, .height = 16, .pitch = 128, .size_bytes = one.len, .format = .rgb565 };
    var papered = rtg.Surface{ .pixels = &two, .width = 64, .height = 16, .pitch = 128, .size_bytes = two.len, .format = .rgb565 };

    const white = graphics.penRGB(255, 255, 255);
    const blue = graphics.penRGB(0, 0, 255);

    // The same italic string twice: once with no paper behind it, once
    // with. Every pixel of ink in the first must be ink in the second.
    //
    // Drawn a glyph at a time that does not hold: an italic glyph leans
    // out of its cell, and the next character's paper would land on the
    // lean of the one before it. Assembled into a strip first, the run is
    // one shape and the overlap is an OR.
    for ([_]struct { surface: *rtg.Surface, mode: graphics.DrawMode }{
        .{ .surface = &plain, .mode = graphics.DRMD_JAM1 },
        .{ .surface = &papered, .mode = graphics.DRMD_JAM2 },
    }) |each| {
        const tags = [_]TagItem{
            .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(each.surface) },
            .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) },
            .{ .tag = graphics.RPTAG_APen, .data = white },
            .{ .tag = graphics.RPTAG_BPen, .data = blue },
            .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FSF_ITALIC },
            .{ .tag = graphics.RPTAG_DrMd, .data = each.mode },
            .{},
        };
        const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
        base(gb).Move(rp, 1, 9);
        base(gb).Text(rp, "MMMM", 4);
        base(gb).FreeRastPort(rp);
    }

    const ink_plain = countOf(&plain, 0xFFFF);
    const ink_papered = countOf(&papered, 0xFFFF);
    try testing.expect(ink_plain > 0);
    try testing.expectEqual(ink_plain, ink_papered);

    base(gb).CloseFont(font);
    try tearDown(gb);
}

test "a scroll reads through the clip, so a window moves its own pixels" {
    const gb = try setUp();
    defer kexec.deinit();

    // A display of 16x8 with a window of 8x4 at (4,2) on it, which is a
    // clip target: the RastPort draws at its own corner.
    var display_pixels: [16 * 8 * 2]u8 = @splat(0);
    var display = rtg.Surface{
        .pixels = &display_pixels,
        .width = 16,
        .height = 8,
        .pitch = 32,
        .size_bytes = display_pixels.len,
        .format = .rgb565,
    };
    var target = graphics.ClipTarget{
        .rect = .{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 },
        .surface = &display,
        .dx = 4,
        .dy = 2,
    };
    const clip = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&display) },
        .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) },
        .{ .tag = graphics.RPTAG_ClipTargets, .data = @intFromPtr(&target) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;

    // A row of its own colour in each of the window's four rows.
    const pens = [_]u32{ graphics.penRGB(255, 0, 0), graphics.penRGB(0, 255, 0), graphics.penRGB(0, 0, 255), graphics.penRGB(255, 255, 255) };
    for (pens, 0..) |pen, row| {
        const one = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = pen }, .{} };
        base(gb).SetRPAttrs(rp, &one);
        base(gb).RectFill(rp, &.{ .min_x = 0, .min_y = @intCast(row), .max_x = 8, .max_y = @intCast(row + 1) });
    }
    const red = pixelAt(&display, 4, 2);
    const green = pixelAt(&display, 4, 3);
    const blue = pixelAt(&display, 4, 4);

    // Up by one row: what was the second row is the first.
    try testing.expect(base(gb).ScrollRaster(rp, 0, 1, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 }));
    try testing.expectEqual(green, pixelAt(&display, 4, 2));
    try testing.expectEqual(blue, pixelAt(&display, 4, 3));
    // The display outside the window is untouched: the pixels were read
    // through the target and not off the surface at those coordinates.
    try testing.expectEqual(@as(u16, 0), pixelAt(&display, 0, 0));
    try testing.expectEqual(@as(u16, 0), pixelAt(&display, 12, 2));

    // Down by one, which reads its rows from the end. Every row moves, the
    // last one too: a copy walked the wrong way would smear the first row
    // down through the others.
    for (pens, 0..) |pen, row| {
        const one = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = pen }, .{} };
        base(gb).SetRPAttrs(rp, &one);
        base(gb).RectFill(rp, &.{ .min_x = 0, .min_y = @intCast(row), .max_x = 8, .max_y = @intCast(row + 1) });
    }
    try testing.expect(base(gb).ScrollRaster(rp, 0, -1, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 }));
    try testing.expectEqual(red, pixelAt(&display, 4, 3));
    try testing.expectEqual(green, pixelAt(&display, 4, 4));
    try testing.expectEqual(blue, pixelAt(&display, 4, 5));
    // And across: right by one, read from the end of each row.
    const across = [_]u32{ graphics.penRGB(255, 0, 0), graphics.penRGB(0, 255, 0), graphics.penRGB(0, 0, 255) };
    for (across, 0..) |pen, column| {
        const one = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = pen }, .{} };
        base(gb).SetRPAttrs(rp, &one);
        base(gb).RectFill(rp, &.{ .min_x = @intCast(column), .min_y = 0, .max_x = @intCast(column + 1), .max_y = 4 });
    }
    try testing.expect(base(gb).ScrollRaster(rp, -1, 0, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 }));
    try testing.expectEqual(red, pixelAt(&display, 5, 2));
    try testing.expectEqual(green, pixelAt(&display, 6, 2));
    try testing.expectEqual(blue, pixelAt(&display, 7, 2));

    // Covered: a window kept in two places moves both halves, and each
    // half comes from where it is kept.
    var kept_pixels: [4 * 4 * 2]u8 = @splat(0);
    var kept = rtg.Surface{
        .pixels = &kept_pixels,
        .width = 4,
        .height = 4,
        .pitch = 8,
        .size_bytes = kept_pixels.len,
        .format = .rgb565,
    };
    var right = graphics.ClipTarget{
        .rect = .{ .min_x = 4, .min_y = 0, .max_x = 8, .max_y = 4 },
        .surface = &kept,
        .dx = -4,
        .dy = 0,
    };
    target.rect = .{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 4 };
    target.next = &right;
    for (pens, 0..) |pen, row| {
        const one = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = pen }, .{} };
        base(gb).SetRPAttrs(rp, &one);
        base(gb).RectFill(rp, &.{ .min_x = 0, .min_y = @intCast(row), .max_x = 8, .max_y = @intCast(row + 1) });
    }
    try testing.expectEqual(red, pixelAt(&kept, 0, 0));
    try testing.expect(base(gb).ScrollRaster(rp, 0, 1, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 }));
    try testing.expectEqual(green, pixelAt(&display, 4, 2)); // the half on the display
    try testing.expectEqual(green, pixelAt(&kept, 0, 0)); // the half that is kept

    // What nothing kept cannot be moved, and then nothing is: the caller
    // is told so and draws it again.
    target.next = null;
    const was = pixelAt(&display, 4, 2);
    try testing.expect(!base(gb).ScrollRaster(rp, 0, 1, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 }));
    try testing.expectEqual(was, pixelAt(&display, 4, 2));

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

const fontimage = graphics.fontimage;

/// A glyph of the tests' fonts: a box of `rows` rows of `bytes`, which
/// are `rows * pitchOf(kind, width)` long.
fn testGlyph(code: u32, advance: i16, left: i16, top: i16, width: u16, rows: u16, bytes: []const u8) fontimage.GlyphSpec {
    return .{ .code = code, .advance = advance, .left = left, .top = top, .width = width, .rows = rows, .pixels = bytes };
}

/// 8 rows, 8 wide: '?' the default and 'a', 'b' a bar each.
fn listSpec(style: graphics.FontStyle) fontimage.Spec {
    return .{
        .height = 8,
        .baseline = 6,
        .x_size = 8,
        .style = style,
        .default_char = '?',
        .glyphs = &.{
            testGlyph('?', 8, 0, 0, 8, 1, &.{0xFF}),
            testGlyph('a', 8, 0, 2, 8, 1, &.{0xFF}),
            testGlyph('b', 8, 0, 4, 8, 1, &.{0xFF}),
        },
    };
}
const list_font: [fontimage.imageSize(listSpec(0))]u8 align(4) = fontimage.build(listSpec(0));
const list_font_extended: [fontimage.imageSize(listSpec(graphics.FSF_EXTENDED))]u8 align(4) =
    fontimage.build(listSpec(graphics.FSF_EXTENDED));

/// 10 rows, baseline 8, proportional: 'i' one column and two to the
/// next, 'm' five and six, 'j' reaching one back under the one before,
/// and 'W' 20 wide and 24 tall, past the old limits both ways. '?' is
/// the default.
const prop_spec = fontimage.Spec{
    .height = 24,
    .baseline = 20,
    .x_size = 6,
    .default_char = '?',
    .glyphs = &.{
        testGlyph('?', 6, 0, 10, 4, 1, &.{0xF0}),
        testGlyph('W', 22, 1, 0, 20, 24, &(@as([72]u8, @splat(0xFF)))),
        testGlyph('i', 2, 0, 12, 1, 8, &(@as([8]u8, @splat(0x80)))),
        testGlyph('j', 2, -1, 12, 2, 1, &.{0xC0}),
        testGlyph('m', 6, 0, 14, 5, 1, &.{0xF8}),
    },
};
const prop_font: [fontimage.imageSize(prop_spec)]u8 align(4) = fontimage.build(prop_spec);

/// 4 rows, coverage: 'o' two pixels, full and about half.
const alpha_spec = fontimage.Spec{
    .height = 4,
    .baseline = 3,
    .x_size = 3,
    .kind = .alpha4,
    .default_char = 'o',
    .glyphs = &.{testGlyph('o', 3, 0, 1, 2, 1, &.{0xF7})},
};
const alpha_font: [fontimage.imageSize(alpha_spec)]u8 align(4) = fontimage.build(alpha_spec);

/// 4 rows, colour: 'c' is red, then the pen, then nothing.
const colour_spec = fontimage.Spec{
    .height = 4,
    .baseline = 3,
    .x_size = 4,
    .kind = .indexed8,
    .default_char = 'c',
    .palette = &.{ 0, 0xFFFF_0000, 0xFFFF_FFFF },
    .pen_index = 2,
    .glyphs = &.{testGlyph('c', 4, 0, 1, 3, 1, &.{ 1, 2, 0 })},
};
const colour_font: [fontimage.imageSize(colour_spec)]u8 align(4) = fontimage.build(colour_spec);

/// 4 rows, 32-bit colour: 'r' is red whole, green covering 0x80 of 0xFF,
/// blue covering 0x7F, and a colour covering nothing.
const rgba_spec = fontimage.Spec{
    .height = 4,
    .baseline = 3,
    .x_size = 5,
    .kind = .rgba32,
    .default_char = 'r',
    .glyphs = &.{testGlyph('r', 5, 0, 1, 4, 1, &.{
        0xFF, 0,    0,    0xFF,
        0,    0xFF, 0,    0x80,
        0,    0,    0xFF, 0x7F,
        0x12, 0x34, 0x56, 0,
    })},
};
const rgba_font: [fontimage.imageSize(rgba_spec)]u8 align(4) = fontimage.build(rgba_spec);

test "font images: built, checked, and refused when they do not hold together" {
    try testing.expect(fontimage.check(&prop_font, prop_font.len));
    try testing.expect(fontimage.check(&alpha_font, alpha_font.len));
    try testing.expect(fontimage.check(&colour_font, colour_font.len));
    const image: *const fontimage.FontImage = @ptrCast(&prop_font);
    try testing.expect(image.flags & graphics.FPF_PROPORTIONAL != 0);
    try testing.expectEqual(@as(u16, 20), image.max_width);
    // Four ranges: '?', 'W', 'i'..'j', 'm'.
    try testing.expectEqual(@as(u32, 4), image.range_count);
    try testing.expectEqual(@as(i16, -1), fontimage.find(image, 'j').?.left);
    try testing.expect(fontimage.find(image, 'k') == null);
    try testing.expectEqual(fontimage.find(image, '?').?, fontimage.glyphFor(null, image, 'k'));

    // Built whole: the longwords add up to zero, and a changed byte
    // shows.
    try testing.expect(fontimage.sound(&prop_font, prop_font.len));
    try testing.expect(fontimage.sound(&rom_fonts.pospaz8_image, rom_fonts.pospaz8_image.len));
    var bent: [alpha_font.len]u8 align(4) = alpha_font;
    bent[bent.len - 1] ^= 1;
    try testing.expect(!fontimage.sound(&bent, bent.len));
    try testing.expectEqual(image.checksum, fontimage.checksumOf(&prop_font, prop_font.len));

    // Cut short, or with the default gone, it is refused.
    try testing.expect(!fontimage.check(&prop_font, prop_font.len - 1));
    var broken: [prop_font.len]u8 align(4) = prop_font;
    const header: *fontimage.FontImage = @ptrCast(&broken);
    header.default_char = 'k';
    try testing.expect(!fontimage.check(&broken, broken.len));
    broken = prop_font;
    header.kind = @enumFromInt(9);
    try testing.expect(!fontimage.check(&broken, broken.len));
    var colour: [colour_font.len]u8 align(4) = colour_font;
    const colour_header: *fontimage.FontImage = @ptrCast(&colour);
    colour_header.pen_index = 3;
    try testing.expect(!fontimage.check(&colour, colour.len));

    // 32-bit colour: four bytes a pixel, no palette, nothing of the
    // pen's; a row shorter than its pixels is refused.
    try testing.expect(fontimage.check(&rgba_font, rgba_font.len));
    try testing.expect(fontimage.sound(&rgba_font, rgba_font.len));
    try testing.expectEqual(@as(u32, 16), fontimage.pitchOf(.rgba32, 4));
    const rgba_image: *const fontimage.FontImage = @ptrCast(&rgba_font);
    try testing.expectEqual(@as(u32, 0), rgba_image.palette_count);
    try testing.expectEqual(fontimage.NO_PEN, rgba_image.pen_index);
    try testing.expectEqual(@as(u16, 16), fontimage.find(rgba_image, 'r').?.pitch);
    var narrow: [rgba_font.len]u8 align(4) = rgba_font;
    const narrow_header: *fontimage.FontImage = @ptrCast(&narrow);
    const narrow_glyphs: [*]fontimage.Glyph = @ptrCast(@alignCast(@as([*]u8, &narrow) + narrow_header.glyphs));
    narrow_glyphs[0].pitch = 15;
    try testing.expect(!fontimage.check(&narrow, narrow.len));
}

test "text in any shape: proportional, large, coverage and colour" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const white = graphics.penRGB(255, 255, 255);
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = white },
        .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(0, 0, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var prop = fonts.TextFont{ .node = .{ .name = "prop.font" }, .image = @ptrCast(&prop_font) };
    try testing.expect(base(gb).AddFont(@ptrCast(&prop)));
    const use_prop = [_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&prop) }, .{} };
    base(gb).SetRPAttrs(rp, &use_prop);

    var proportional: u32 = 0;
    var nominal: u32 = 0;
    const ask = [_]TagItem{
        .{ .tag = graphics.RPTAG_FontProportional, .data = @intFromPtr(&proportional) },
        .{ .tag = graphics.RPTAG_FontWidth, .data = @intFromPtr(&nominal) },
        .{},
    };
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(@as(u32, 1), proportional);
    try testing.expectEqual(@as(u32, 6), nominal);

    // Each character its own advance; one it does not have is '?'.
    try testing.expectEqual(@as(i32, 2 + 6 + 6), base(gb).TextLength(rp, "imk", 3));
    // 'j' reaches one back: the extent starts left of the point.
    var room: graphics.TextExtent = .{};
    base(gb).TextExtent(rp, "j", 1, &room);
    try testing.expectEqual(@as(i32, -1), room.extent.min_x);
    try testing.expectEqual(@as(i32, 2), room.width);

    // Drawn: 'i' at column 4 is one column eight rows tall, 'm' after it
    // at 6 a run of five on row 14, and 'j' after that reaches back to 11.
    base(gb).Move(rp, 4, 20);
    base(gb).Text(rp, "imj", 3);
    try testing.expectEqual(@as(u32, 8 + 5 + 2), litCount(&surface));
    try testing.expect(pixelAt(&surface, 4, 12) != 0 and pixelAt(&surface, 4, 19) != 0);
    try testing.expect(pixelAt(&surface, 6, 14) != 0 and pixelAt(&surface, 10, 14) != 0);
    try testing.expect(pixelAt(&surface, 11, 12) != 0 and pixelAt(&surface, 12, 12) != 0);
    var at: graphics.Point = .{};
    const where = [_]TagItem{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&at) }, .{} };
    base(gb).GetRPAttrs(rp, &where);
    try testing.expectEqual(@as(i32, 14), at.x);

    // 'W' is 20 wide and 24 tall, both past what one u16 row and one
    // strip band held: every pixel of it lands.
    @memset(&pixels, 0);
    base(gb).Move(rp, 0, 20);
    base(gb).Text(rp, "W", 1);
    try testing.expectEqual(@as(u32, 20 * 24), litCount(&surface));
    try testing.expect(pixelAt(&surface, 1, 0) != 0 and pixelAt(&surface, 20, 23) != 0);
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 0, 0));

    // Fitting from the end: "mim" in 9 columns is "im" backward, "mi"
    // forward.
    const text = "mim";
    try testing.expectEqual(@as(u32, 2), base(gb).TextFit(rp, text[2..].ptr, 3, &room, null, graphics.TEXT_BACKWARD, 9, 0));
    try testing.expectEqual(@as(i32, 8), room.width);
    try testing.expectEqual(@as(u32, 2), base(gb).TextFit(rp, text, 3, &room, null, graphics.TEXT_FORWARD, 9, 0));
    try testing.expectEqual(@as(u32, 1), base(gb).TextFit(rp, text, 3, &room, null, graphics.TEXT_FORWARD, 7, 0));
    // A fit ends where a character does, forward and backward: "m€m" is
    // five bytes, the € drawn as the default '?', and 12 columns hold
    // "m€" or "€m"; 11 hold one "m", never part of the €.
    const euro = "m\xE2\x82\xACm";
    try testing.expectEqual(@as(u32, 4), base(gb).TextFit(rp, euro, 5, &room, null, graphics.TEXT_FORWARD, 12, 0));
    try testing.expectEqual(@as(u32, 1), base(gb).TextFit(rp, euro, 5, &room, null, graphics.TEXT_FORWARD, 11, 0));
    try testing.expectEqual(@as(u32, 4), base(gb).TextFit(rp, euro[4..].ptr, 5, &room, null, graphics.TEXT_BACKWARD, 12, 0));
    try testing.expectEqual(@as(u32, 1), base(gb).TextFit(rp, euro[4..].ptr, 5, &room, null, graphics.TEXT_BACKWARD, 11, 0));

    // Coverage: the pen at full and at 7/15 over black.
    var alpha = fonts.TextFont{ .node = .{ .name = "alpha.font" }, .image = @ptrCast(&alpha_font) };
    const use_alpha = [_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&alpha) }, .{} };
    base(gb).SetRPAttrs(rp, &use_alpha);
    @memset(&pixels, 0);
    base(gb).Move(rp, 0, 3);
    base(gb).Text(rp, "o", 1);
    const half = rastport.packPen(.rgb565, drawing.over(graphics.penARGB(255 * 7 / 15, 255, 255, 255), 0xFF00_0000)).?;
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 0, 1));
    try testing.expectEqual(@as(u16, @intCast(half)), pixelAt(&surface, 1, 1));
    try testing.expectEqual(@as(u32, 2), litCount(&surface));
    // JAM2 lays the paper over the cell first, and the ink over that.
    const jam2 = [_]TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM2 }, .{} };
    base(gb).SetRPAttrs(rp, &jam2);
    @memset(&pixels, 0);
    base(gb).Move(rp, 0, 3);
    base(gb).Text(rp, "o", 1);
    try testing.expectEqual(@as(u32, 3 * 4), litCount(&surface));
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 2, 1));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 0, 1));
    const jam1 = [_]TagItem{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} };
    base(gb).SetRPAttrs(rp, &jam1);

    // Colour: red as the font has it, then the pen as the RastPort has it.
    var colour = fonts.TextFont{ .node = .{ .name = "colour.font" }, .image = @ptrCast(&colour_font) };
    const use_colour = [_]TagItem{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&colour) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 255, 0) },
        .{},
    };
    base(gb).SetRPAttrs(rp, &use_colour);
    @memset(&pixels, 0);
    base(gb).Move(rp, 0, 3);
    base(gb).Text(rp, "c", 1);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 0, 1));
    try testing.expectEqual(@as(u16, 0x07E0), pixelAt(&surface, 1, 1));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 2, 1));
    // Bold draws it again one right: the pen where red was not.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FSF_BOLD }, .{} });
    @memset(&pixels, 0);
    base(gb).Move(rp, 0, 3);
    base(gb).Text(rp, "c", 1);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 0, 1));
    try testing.expectEqual(@as(u16, 0x07E0), pixelAt(&surface, 1, 1));
    try testing.expectEqual(@as(u16, 0x07E0), pixelAt(&surface, 2, 1));

    base(gb).FreeRastPort(rp);
    try testing.expect(base(gb).RemFont(@ptrCast(&prop)));
    try tearDown(gb);
}

test "a pixel's size: the library's own figure is rtg.library's for every format" {
    const gb = try setUp();
    defer kexec.deinit();
    // Every format there is, and numbers no format has: one past the
    // last, and the largest the format's byte holds.
    var number: u32 = 0;
    while (number <= std.math.maxInt(u8)) : (number += 1) {
        const format: rtg.bitmaps.PixelFormat = @enumFromInt(number);
        try testing.expectEqual(gb.rtg_base.RtgFormatBits(number), rastport.formatBits(format));
    }
    // The formats are not all unknown to both.
    try testing.expectEqual(@as(u32, 32), rastport.formatBits(.bgra32));
    try testing.expectEqual(@as(u32, 16), rastport.formatBits(.rgb565));
    try testing.expectEqual(@as(u32, 1), rastport.formatBits(.mono1));
    try testing.expectEqual(@as(u32, 0), rastport.formatBits(@enumFromInt(9)));
    try tearDown(gb);
}

/// The pixel at (x, y) of a surface of two or four bytes a pixel, read a
/// byte at a time, the first the lowest.
fn pixelOf(surface: *const rtg.Surface, x: u32, y: u32) u32 {
    const bytes = rastport.formatBits(surface.format) / 8;
    const at = surface.pixels.? + @as(usize, y) * surface.pitch + x * bytes;
    var value: u32 = 0;
    for (0..bytes) |i| value |= @as(u32, at[i]) << @intCast(i * 8);
    return value;
}

/// Every pixel of a surface set to `pen`.
fn groundOf(surface: *const rtg.Surface, pen: graphics.Pen) void {
    const bytes = rastport.formatBits(surface.format) / 8;
    const value = rastport.packPen(surface.format, pen).?;
    var at: usize = 0;
    while (at < surface.size_bytes) : (at += bytes) {
        for (0..bytes) |i| surface.pixels.?[at + i] = @truncate(value >> @intCast(i * 8));
    }
}

/// What `colour` laid over `ground` by its alpha is on a surface of
/// `format`: over the ground as the surface holds it, which on rgb565 is
/// the nearest colour of its 65536.
fn laidOver(format: rtg.bitmaps.PixelFormat, colour: graphics.Pen, ground: graphics.Pen) u32 {
    const held = rastport.unpackPen(format, rastport.packPen(format, ground).?);
    return rastport.packPen(format, drawing.over(colour, held)).?;
}

/// A font of 32-bit colour drawn in every draw mode on a surface of
/// `format`: each pixel its own colour, laid over by its coverage,
/// whatever the pens are.
fn rgbaText(format: rtg.bitmaps.PixelFormat) !void {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [16 * 8 * 4]u8 = @splat(0);
    const bytes = rastport.formatBits(format) / 8;
    var surface = sizedSurface(pixels[0 .. 16 * 8 * bytes], format, 16, 8);
    const black = graphics.penRGB(0, 0, 0);
    const white = graphics.penRGB(255, 255, 255);
    const yellow = graphics.penRGB(255, 255, 0);
    const purple = graphics.penRGB(128, 0, 128);
    const red = graphics.penARGB(0xFF, 0xFF, 0, 0);
    const green = graphics.penARGB(0x80, 0, 0xFF, 0);
    const blue = graphics.penARGB(0x7F, 0, 0, 0xFF);
    var font = fonts.TextFont{ .node = .{ .name = "rgba.font" }, .image = @ptrCast(&rgba_font) };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = yellow },
        .{ .tag = graphics.RPTAG_BPen, .data = purple },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&font) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    const on_black = laidOver(format, black, black);

    // It is measured as any font: its advance.
    try testing.expectEqual(@as(i32, 10), base(gb).TextLength(rp, "rr", 2));

    // JAM1: the colours over what is there, by how much each covers.
    // The pen is yellow and nothing of the letter is.
    groundOf(&surface, black);
    base(gb).Move(rp, 1, 3);
    base(gb).Text(rp, "r", 1);
    try testing.expectEqual(laidOver(format, red, black), pixelOf(&surface, 1, 1));
    try testing.expectEqual(laidOver(format, green, black), pixelOf(&surface, 2, 1));
    try testing.expectEqual(laidOver(format, blue, black), pixelOf(&surface, 3, 1));
    try testing.expectEqual(on_black, pixelOf(&surface, 4, 1));
    try testing.expectEqual(on_black, pixelOf(&surface, 1, 0));
    try testing.expectEqual(on_black, pixelOf(&surface, 1, 2));
    const port: *rastport.RastPort = @ptrCast(@alignCast(rp));
    try testing.expectEqual(@as(i32, 6), port.cp_x);
    // Over white the half-covered pixels come out lighter.
    groundOf(&surface, white);
    base(gb).Move(rp, 1, 3);
    base(gb).Text(rp, "r", 1);
    try testing.expectEqual(laidOver(format, red, white), pixelOf(&surface, 1, 1));
    try testing.expectEqual(laidOver(format, green, white), pixelOf(&surface, 2, 1));
    try testing.expectEqual(laidOver(format, blue, white), pixelOf(&surface, 3, 1));
    try testing.expectEqual(laidOver(format, white, white), pixelOf(&surface, 4, 1));
    try testing.expect(laidOver(format, green, white) != laidOver(format, green, black));

    // JAM2: the paper under the cell, the colours over the paper.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM2 }, .{} });
    groundOf(&surface, black);
    base(gb).Move(rp, 1, 3);
    base(gb).Text(rp, "r", 1);
    const paper = laidOver(format, purple, black);
    try testing.expectEqual(laidOver(format, red, purple), pixelOf(&surface, 1, 1));
    try testing.expectEqual(laidOver(format, green, purple), pixelOf(&surface, 2, 1));
    try testing.expectEqual(laidOver(format, blue, purple), pixelOf(&surface, 3, 1));
    try testing.expectEqual(paper, pixelOf(&surface, 4, 1));
    try testing.expectEqual(paper, pixelOf(&surface, 5, 1));
    try testing.expectEqual(paper, pixelOf(&surface, 1, 0));
    try testing.expectEqual(paper, pixelOf(&surface, 5, 3));
    try testing.expectEqual(on_black, pixelOf(&surface, 6, 1));
    try testing.expectEqual(on_black, pixelOf(&surface, 0, 1));
    try testing.expectEqual(on_black, pixelOf(&surface, 1, 4));

    // Inverse video swaps the pens, so the paper is the other one, and
    // the letter keeps its colours.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM2 | graphics.DRMD_INVERSVID }, .{} });
    groundOf(&surface, black);
    base(gb).Move(rp, 1, 3);
    base(gb).Text(rp, "r", 1);
    try testing.expectEqual(laidOver(format, red, yellow), pixelOf(&surface, 1, 1));
    try testing.expectEqual(laidOver(format, green, yellow), pixelOf(&surface, 2, 1));
    try testing.expectEqual(laidOver(format, blue, yellow), pixelOf(&surface, 3, 1));
    try testing.expectEqual(laidOver(format, yellow, black), pixelOf(&surface, 4, 1));
    // With no paper it changes nothing.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 | graphics.DRMD_INVERSVID }, .{} });
    groundOf(&surface, black);
    base(gb).Move(rp, 1, 3);
    base(gb).Text(rp, "r", 1);
    try testing.expectEqual(laidOver(format, red, black), pixelOf(&surface, 1, 1));
    try testing.expectEqual(laidOver(format, green, black), pixelOf(&surface, 2, 1));
    try testing.expectEqual(on_black, pixelOf(&surface, 4, 1));

    // Complement inverts where the letter covers half a pixel or more,
    // and drawn twice it is gone.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_COMPLEMENT }, .{} });
    groundOf(&surface, black);
    base(gb).Move(rp, 1, 3);
    base(gb).Text(rp, "r", 1);
    try testing.expect(pixelOf(&surface, 1, 1) != on_black);
    try testing.expectEqual(pixelOf(&surface, 1, 1), pixelOf(&surface, 2, 1));
    try testing.expectEqual(on_black, pixelOf(&surface, 3, 1));
    try testing.expectEqual(on_black, pixelOf(&surface, 4, 1));
    base(gb).Move(rp, 1, 3);
    base(gb).Text(rp, "r", 1);
    for (0..8) |y| for (0..16) |x| try testing.expectEqual(on_black, pixelOf(&surface, @intCast(x), @intCast(y)));

    // Bold is the letter over itself one to the right: of two pixels
    // that meet, the one covering more.
    base(gb).SetRPAttrs(rp, &.{
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 },
        .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FSF_BOLD },
        .{},
    });
    groundOf(&surface, black);
    base(gb).Move(rp, 1, 3);
    base(gb).Text(rp, "r", 1);
    try testing.expectEqual(laidOver(format, red, black), pixelOf(&surface, 1, 1));
    try testing.expectEqual(laidOver(format, red, black), pixelOf(&surface, 2, 1));
    try testing.expectEqual(laidOver(format, green, black), pixelOf(&surface, 3, 1));
    try testing.expectEqual(laidOver(format, blue, black), pixelOf(&surface, 4, 1));
    try testing.expectEqual(on_black, pixelOf(&surface, 5, 1));

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

test "text of 32-bit colour on rgb565: each pixel its own colour in every draw mode" {
    try rgbaText(.rgb565);
}

test "text of 32-bit colour on bgra32: each pixel its own colour in every draw mode" {
    try rgbaText(.bgra32);
}

/// 12 rows, baseline 10, ink: a font taller than the lines it is a
/// fallback on. 'x' is three columns of all twelve rows, 'e' two pixels
/// a row above the baseline, 'o' one pixel, and 'b' is here as it is in
/// `list_font`.
fn tallSpec(style: graphics.FontStyle) fontimage.Spec {
    return .{
        .height = 12,
        .baseline = 10,
        .x_size = 5,
        .style = style,
        .default_char = '?',
        .glyphs = &.{
            testGlyph('?', 5, 0, 0, 1, 1, &.{0x80}),
            testGlyph('b', 5, 0, 0, 1, 1, &.{0x80}),
            testGlyph('e', 4, 0, 9, 2, 1, &.{0xC0}),
            testGlyph('o', 6, 0, 4, 1, 1, &.{0x80}),
            testGlyph('x', 5, 0, 0, 3, 12, &(@as([12]u8, @splat(0xE0)))),
        },
    };
}
const tall_font: [fontimage.imageSize(tallSpec(0))]u8 align(4) = fontimage.build(tallSpec(0));
const tall_font_bold: [fontimage.imageSize(tallSpec(graphics.FSF_BOLD))]u8 align(4) =
    fontimage.build(tallSpec(graphics.FSF_BOLD));
const list_font_bold: [fontimage.imageSize(listSpec(graphics.FSF_BOLD))]u8 align(4) =
    fontimage.build(listSpec(graphics.FSF_BOLD));

/// 4 rows, baseline 3, coverage: 's' two pixels, full and about half.
const soft_spec = fontimage.Spec{
    .height = 4,
    .baseline = 3,
    .x_size = 3,
    .kind = .alpha4,
    .default_char = '?',
    .glyphs = &.{
        testGlyph('?', 3, 0, 1, 2, 1, &.{0xFF}),
        testGlyph('s', 3, 0, 1, 2, 1, &.{0xF7}),
    },
};
const soft_font: [fontimage.imageSize(soft_spec)]u8 align(4) = fontimage.build(soft_spec);

test "fallback fonts: a character the font lacks is drawn from the chain, on the font's own line" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(0, 0, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    // The chain: the 8-row font of the line, then a taller one of ink,
    // then a smaller one of coverage.
    var soft = fonts.TextFont{ .node = .{ .name = "soft.font" }, .image = @ptrCast(&soft_font) };
    var tall = fonts.TextFont{ .node = .{ .name = "tall.font" }, .image = @ptrCast(&tall_font), .fallback = &soft };
    var line = fonts.TextFont{ .node = .{ .name = "line.font" }, .image = @ptrCast(&list_font), .fallback = &tall };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) }, .{} });

    // Whose glyph: the font's own before a fallback's, the first
    // fallback's that has one, the base letter's from whichever has
    // that, and the font's own default when none has anything.
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "b", 1)); // its own, though tall has one
    try testing.expectEqual(@as(i32, 5), base(gb).TextLength(rp, "x", 1)); // tall's
    try testing.expectEqual(@as(i32, 3), base(gb).TextLength(rp, "s", 1)); // soft's, past tall
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "k", 1)); // the line's '?', not tall's
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "\xC3\xA1", 2)); // á as the line's a
    try testing.expectEqual(@as(i32, 4), base(gb).TextLength(rp, "\xC3\xA9", 2)); // é as tall's e
    try testing.expectEqual(@as(i32, 8 + 5 + 8 + 3), base(gb).TextLength(rp, "axas", 4));

    // Drawn on the line: its top is row 4. 'a' is the line's bar on row
    // 6; 'x' after it is three columns of the line's eight rows, the four
    // rows it has above the line left out, and nothing below it.
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "ax", 2);
    try testing.expectEqual(@as(u32, 8 + 3 * 8), litCount(&surface));
    try testing.expect(pixelAt(&surface, 2, 6) != 0 and pixelAt(&surface, 9, 6) != 0);
    try testing.expect(pixelAt(&surface, 10, 4) != 0 and pixelAt(&surface, 12, 11) != 0);
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 10, 3));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 10, 12));
    var at: graphics.Point = .{};
    base(gb).GetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&at) }, .{} });
    try testing.expectEqual(@as(i32, 2 + 8 + 5), at.x);

    // The two baselines together: tall's 'e' is a row above its
    // baseline, so a row above the line's, on row 9.
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "e", 1);
    try testing.expectEqual(@as(u32, 2), litCount(&surface));
    try testing.expect(pixelAt(&surface, 2, 9) != 0 and pixelAt(&surface, 3, 9) != 0);

    // A run of ink and a run of coverage in one string: soft's 's' two
    // rows above the baseline, whole and then about half.
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "xs", 2);
    try testing.expectEqual(@as(u32, 3 * 8 + 2), litCount(&surface));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 7, 8));
    try testing.expect(pixelAt(&surface, 8, 8) != 0 and pixelAt(&surface, 8, 8) != 0xFFFF);

    // Measured as drawn, and as tall as the line whatever the text
    // holds.
    var room: graphics.TextExtent = .{};
    base(gb).TextExtent(rp, "ax", 2, &room);
    try testing.expectEqual(@as(i32, 13), room.width);
    try testing.expectEqual(graphics.Rect{ .min_x = 0, .min_y = -6, .max_x = 13, .max_y = 2 }, room.extent);
    const text = "axs";
    try testing.expectEqual(@as(u32, 2), base(gb).TextFit(rp, text, 3, &room, null, graphics.TEXT_FORWARD, 14, 0));
    try testing.expectEqual(@as(i32, 13), room.width);
    try testing.expectEqual(@as(u32, 3), base(gb).TextFit(rp, text, 3, &room, null, graphics.TEXT_FORWARD, 16, 0));
    try testing.expectEqual(@as(u32, 2), base(gb).TextFit(rp, text[2..].ptr, 3, &room, null, graphics.TEXT_BACKWARD, 9, 0));
    try testing.expectEqual(@as(i32, 8), room.width);

    // The paper is the line's too: under JAM2 the eight rows under the
    // thirteen columns, and not a row of what tall has above them.
    @memset(&pixels, 0);
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM2 }, .{} });
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "ax", 2);
    try testing.expectEqual(@as(u32, 13 * 8), litCount(&surface));
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 13, 4));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 12, 4));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} });

    // The line's styles on a fallback's glyph. Bold: each a pixel wider,
    // and 'x' drawn over itself one to the right.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FSF_BOLD }, .{} });
    try testing.expectEqual(@as(i32, 9 + 6 + 4), base(gb).TextLength(rp, "axs", 3));
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "x", 1);
    try testing.expectEqual(@as(u32, 4 * 8), litCount(&surface));
    // A fallback that is a bold face is not made bold again.
    var tall_bold = fonts.TextFont{ .node = .{ .name = "tall.font" }, .image = @ptrCast(&tall_font_bold) };
    line.fallback = &tall_bold;
    try testing.expectEqual(@as(i32, 5), base(gb).TextLength(rp, "x", 1));
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "x", 1);
    try testing.expectEqual(@as(u32, 3 * 8), litCount(&surface));
    // Under a line that is a bold face a plain fallback is made bold,
    // with no style set at all.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FS_NORMAL }, .{} });
    var line_bold = fonts.TextFont{ .node = .{ .name = "line.font" }, .image = @ptrCast(&list_font_bold), .fallback = &tall };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line_bold) }, .{} });
    try testing.expectEqual(@as(i32, 8 + 6), base(gb).TextLength(rp, "ax", 2));
    line_bold.fallback = &tall_bold;
    try testing.expectEqual(@as(i32, 8 + 5), base(gb).TextLength(rp, "ax", 2));

    // Italic leans by the line's rows: the upper four of its eight one
    // to the right, whatever rows of its own the glyph has there.
    line.fallback = &tall;
    base(gb).SetRPAttrs(rp, &.{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) },
        .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FSF_ITALIC },
        .{},
    });
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "x", 1);
    try testing.expectEqual(@as(u32, 3 * 8), litCount(&surface));
    try testing.expect(pixelAt(&surface, 2, 4) == 0 and pixelAt(&surface, 5, 4) != 0);
    try testing.expect(pixelAt(&surface, 2, 11) != 0 and pixelAt(&surface, 5, 11) == 0);
    base(gb).TextExtent(rp, "x", 1, &room);
    try testing.expectEqual(@as(i32, 6), room.extent.max_x);
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FS_NORMAL }, .{} });

    // A line of coverage with a fallback of ink: the line is four rows
    // from row 7, and of tall's twelve the four round its baseline are
    // stencilled.
    soft.fallback = &tall;
    tall.fallback = null;
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&soft) }, .{} });
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "sx", 2);
    try testing.expectEqual(@as(u32, 2 + 3 * 4), litCount(&surface));
    try testing.expect(pixelAt(&surface, 5, 7) != 0 and pixelAt(&surface, 7, 10) != 0);
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 5, 6));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 5, 11));
    soft.fallback = null;

    // A chain is walked eight fonts deep and no further: the ninth is
    // never asked, and two fonts that name each other end the search.
    var links: [graphics.FONT_FALLBACKS + 1]fonts.TextFont = undefined;
    for (&links, 0..) |*link, i| {
        link.* = .{ .node = .{ .name = "link.font" }, .image = @ptrCast(&list_font) };
        if (i + 1 < links.len) link.fallback = &links[i + 1];
    }
    links[links.len - 1].image = @ptrCast(&tall_font);
    var head = fonts.TextFont{ .node = .{ .name = "head.font" }, .image = @ptrCast(&list_font), .fallback = &links[0] };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&head) }, .{} });
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "x", 1));
    head.fallback = &links[1];
    try testing.expectEqual(@as(i32, 5), base(gb).TextLength(rp, "x", 1));
    head.fallback = &links[0];
    links[0].fallback = &head;
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "x", 1));

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

/// 4 rows, baseline 3, coverage: marks where a font puts them, outside
/// its own rows - 'v' a pixel on two rows below them, 'n' one on a row
/// above them.
const marks_spec = fontimage.Spec{
    .height = 4,
    .baseline = 3,
    .x_size = 3,
    .kind = .alpha4,
    .default_char = '?',
    .glyphs = &.{
        testGlyph('?', 3, 0, 1, 2, 1, &.{0xFF}),
        testGlyph('n', 3, 0, -6, 1, 1, &.{0xF0}),
        testGlyph('v', 3, 0, 5, 1, 2, &.{ 0xF0, 0xF0 }),
    },
};
const marks_font: [fontimage.imageSize(marks_spec)]u8 align(4) = fontimage.build(marks_spec);

test "RPTAG_InkOverflow: the ink of coverage above and below the line's rows drawn and measured, the paper the line's alone (0.68)" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(0, 0, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var marks = fonts.TextFont{ .node = .{ .name = "marks.font" }, .image = @ptrCast(&marks_font) };
    var line = fonts.TextFont{ .node = .{ .name = "line.font" }, .image = @ptrCast(&list_font), .fallback = &marks };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) }, .{} });
    var set: u32 = 7;
    base(gb).GetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_InkOverflow, .data = @intFromPtr(&set) }, .{} });
    try testing.expectEqual(@as(u32, 0), set);

    // The line's rows are 4 to 11, its baseline row 10 and marks' on
    // it: 'v' on rows 12 and 13 below them, 'n' on row 1 above them.
    // Without the tag both are cut, and the extent is the line's.
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "vn", 2);
    try testing.expectEqual(@as(u32, 0), litCount(&surface));
    var room: graphics.TextExtent = .{};
    base(gb).TextExtent(rp, "v", 1, &room);
    try testing.expectEqual(@as(i32, -6), room.extent.min_y);
    try testing.expectEqual(@as(i32, 2), room.extent.max_y);

    // With it they are drawn where they lie, and measured so.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_InkOverflow, .data = 1 }, .{} });
    base(gb).GetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_InkOverflow, .data = @intFromPtr(&set) }, .{} });
    try testing.expectEqual(@as(u32, 1), set);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "v", 1);
    try testing.expectEqual(@as(u32, 2), litCount(&surface));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 2, 12));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 2, 13));
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "n", 1);
    try testing.expectEqual(@as(u32, 1), litCount(&surface));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 2, 1));
    base(gb).TextExtent(rp, "v", 1, &room);
    try testing.expectEqual(@as(i32, 8), room.height);
    try testing.expectEqual(@as(i32, -6), room.extent.min_y);
    try testing.expectEqual(@as(i32, 4), room.extent.max_y);
    base(gb).TextExtent(rp, "nv", 2, &room);
    try testing.expectEqual(@as(i32, -9), room.extent.min_y);
    try testing.expectEqual(@as(i32, 4), room.extent.max_y);
    try testing.expectEqual(@as(u32, 1), base(gb).TextFit(rp, "nv", 2, &room, null, graphics.TEXT_FORWARD, 3, 0));
    try testing.expectEqual(@as(i32, -9), room.extent.min_y);
    try testing.expectEqual(@as(i32, 2), room.extent.max_y);

    // Under JAM2 the paper is laid on the line's rows alone: the ink
    // below them lies on what is there.
    @memset(&pixels, 0);
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM2 }, .{} });
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "v", 1);
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 2, 11));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 2, 12));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 3, 12));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 2, 3));
    base(gb).FreeRastPort(rp);

    // Made with it.
    const made_tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_InkOverflow, .data = 1 },
        .{},
    };
    const made = base(gb).CreateRastPortTagList(&made_tags) orelse return error.NoRastPort;
    base(gb).GetRPAttrs(made, &.{ .{ .tag = graphics.RPTAG_InkOverflow, .data = @intFromPtr(&set) }, .{} });
    try testing.expectEqual(@as(u32, 1), set);
    base(gb).FreeRastPort(made);
    try tearDown(gb);
}

/// A font's `render` hook for the tests: it counts what it is asked,
/// and answers each character its own way.
const GlyphMaker = struct {
    calls: u32 = 0,
    /// How often 'l' was asked for: the first time there is no memory.
    later: u32 = 0,
    gb: ?*GraphicsBase = null,
    /// What the hook saw of the store as another task, while it was
    /// asked for 't'.
    lock_was_held: bool = false,
    read_while_making: i32 = 0,

    fn make(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        const maker: *GlyphMaker = @ptrCast(@alignCast(hook.data.?));
        const font: *const fonts.TextFont = @ptrCast(@alignCast(object.?));
        const request: *graphics.GlyphRequest = @ptrCast(@alignCast(message.?));
        maker.calls += 1;
        request.kind = .mono1;
        if (request.flags & graphics.GLYPHREQ_NUMBER != 0) {
            if (request.which != 7) return graphics.GLYPH_NONE;
            return ink(request, 9, &.{0x80});
        }
        switch (request.which) {
            'x' => return ink(request, 11, &.{ 0xE0, 0xA0 }),
            ' ' => {
                request.glyph = .{ .advance = 4 };
                return graphics.GLYPH_OK;
            },
            'l' => {
                maker.later += 1;
                if (maker.later == 1) return graphics.GLYPH_LATER;
                return ink(request, 6, &.{0x80});
            },
            'w' => {
                // 480 columns by 100 rows: more than a block has left.
                request.size = 60 * 100;
                if (request.room < request.size) return graphics.GLYPH_ROOM;
                @memset(request.pixels[0..request.size], 0);
                request.pixels[0] = 0x80;
                request.glyph = .{ .width = 480, .rows = 100, .advance = 7, .pitch = 60 };
                return graphics.GLYPH_OK;
            },
            'k' => {
                // Coverage for a font of ink.
                request.kind = .alpha4;
                return ink(request, 3, &.{0xF0});
            },
            'p' => {
                // Rows shorter than their pixels.
                _ = ink(request, 3, &.{0xE0});
                request.glyph.pitch = 0;
                return graphics.GLYPH_OK;
            },
            'z' => {
                // More rows than bytes written.
                _ = ink(request, 3, &.{0xE0});
                request.glyph.rows = 2;
                return graphics.GLYPH_OK;
            },
            't' => {
                // As another task would find the store just now: its
                // lock taken, and what is kept there to be read.
                const gb = maker.gb.?;
                const store: *kept_glyphs.Store = @ptrCast(@alignCast(font.cache.?));
                var other: sdk.exec.Task = .{ .node = .{ .name = "other" } };
                const cpu = kexec.SysBase.cpu();
                const the_task = cpu.this_task;
                cpu.this_task = &other;
                maker.lock_was_held = !gb.sys_base.AttemptSemaphore(&store.lock);
                maker.read_while_making = fonts.glyphOf(gb, font, 'x').glyph.advance;
                cpu.this_task = the_task;
                return ink(request, 2, &.{0x80});
            },
            else => return graphics.GLYPH_NONE,
        }
    }

    /// A glyph three columns wide, a row for each byte, a row below the
    /// line's top.
    fn ink(request: *graphics.GlyphRequest, advance: i16, rows: []const u8) usize {
        request.size = @intCast(rows.len);
        if (request.room < rows.len) return graphics.GLYPH_ROOM;
        @memcpy(request.pixels[0..rows.len], rows);
        request.glyph = .{ .width = 3, .rows = @intCast(rows.len), .top = 1, .advance = advance, .pitch = 1 };
        return graphics.GLYPH_OK;
    }
};

test "a font's render hook: a glyph the image lacks is made once and kept with the font" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var maker = GlyphMaker{ .gb = gb };
    var hook = sdk.utility.Hook{ .entry = &GlyphMaker.make, .data = &maker };
    // The 8-row font of ink that makes glyphs, and a taller one behind
    // it that has 'x', 'e' and 'o' in its image.
    var tall = fonts.TextFont{ .node = .{ .name = "tall.font" }, .image = @ptrCast(&tall_font) };
    var line = fonts.TextFont{ .node = .{ .name = "made.font" }, .image = @ptrCast(&list_font), .fallback = &tall, .render = &hook };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) }, .{} });

    // A font that was never added draws from its image, and its
    // fallback's, alone.
    try testing.expectEqual(@as(i32, 5), base(gb).TextLength(rp, "x", 1));
    try testing.expectEqual(@as(u32, 0), maker.calls);

    try testing.expect(base(gb).AddFont(&line));
    try testing.expect(line.cache != null);

    // Made the first time it is wanted, by the font itself before its
    // fallback's image is looked in, and never again: measured, fitted
    // and drawn from what was kept.
    try testing.expectEqual(@as(i32, 11), base(gb).TextLength(rp, "x", 1));
    try testing.expectEqual(@as(u32, 1), maker.calls);
    const first = fonts.glyphOf(gb, &line, 'x');
    try testing.expectEqual(@as(*const fonts.TextFont, &line), first.font);
    var room: graphics.TextExtent = .{};
    base(gb).TextExtent(rp, "xax", 3, &room);
    try testing.expectEqual(@as(i32, 11 + 8 + 11), room.width);
    try testing.expectEqual(@as(u32, 2), base(gb).TextFit(rp, "xax", 3, &room, null, graphics.TEXT_FORWARD, 20, 0));
    // The line's top is row 4: 'a' is its bar on row 6, 'x' three
    // columns on row 5 and two of them on row 6.
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "ax", 2);
    try testing.expectEqual(@as(u32, 8 + 3 + 2), litCount(&surface));
    try testing.expect(pixelAt(&surface, 10, 5) != 0 and pixelAt(&surface, 11, 5) != 0 and pixelAt(&surface, 12, 5) != 0);
    try testing.expect(pixelAt(&surface, 10, 6) != 0 and pixelAt(&surface, 12, 6) != 0);
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 11, 6));
    try testing.expectEqual(@as(u32, 1), maker.calls);
    try testing.expectEqual(@as(u32, 1), kept_glyphs.countOf(&line));

    // A glyph without ink is kept as one: its advance and nothing drawn.
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, " ", 1);
    try testing.expectEqual(@as(u32, 0), litCount(&surface));
    try testing.expectEqual(@as(i32, 4), base(gb).TextLength(rp, " ", 1));
    try testing.expectEqual(@as(u32, 2), maker.calls);

    // A character the font has no glyph for is asked for once, and from
    // then on found in the fallback - or as the font's own default -
    // without asking.
    try testing.expectEqual(@as(i32, 6), base(gb).TextLength(rp, "o", 1)); // tall's
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "q", 1)); // the '?'
    try testing.expectEqual(@as(u32, 4), maker.calls);
    try testing.expectEqual(@as(i32, 6 + 8), base(gb).TextLength(rp, "oq", 2));
    try testing.expectEqual(@as(u32, 4), maker.calls);
    try testing.expectEqual(@as(u32, 4), kept_glyphs.countOf(&line));
    // A letter with a mark: itself, then its base letter, each asked of
    // the font once before the fallback's image has the letter.
    try testing.expectEqual(@as(i32, 4), base(gb).TextLength(rp, "\xC3\xA9", 2)); // é as tall's e
    try testing.expectEqual(@as(u32, 6), maker.calls);
    try testing.expectEqual(@as(i32, 4), base(gb).TextLength(rp, "\xC3\xA9", 2));
    try testing.expectEqual(@as(u32, 6), maker.calls);

    // A glyph that could not be made this time is not kept: the text is
    // drawn without it, and the next one asks again.
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "l", 1));
    try testing.expectEqual(@as(u32, 6), kept_glyphs.countOf(&line));
    try testing.expectEqual(@as(i32, 6), base(gb).TextLength(rp, "l", 1));
    try testing.expectEqual(@as(i32, 6), base(gb).TextLength(rp, "l", 1));
    try testing.expectEqual(@as(u32, 8), maker.calls);

    // A glyph larger than the room it was offered is asked for a second
    // time, with room: rendered into a block of its own size, and what
    // was kept before it stays where it is.
    try testing.expectEqual(@as(i32, 7), base(gb).TextLength(rp, "w", 1));
    try testing.expectEqual(@as(u32, 10), maker.calls);
    try testing.expectEqual(@as(i32, 7 + 11), base(gb).TextLength(rp, "wx", 2));
    try testing.expectEqual(@as(u32, 10), maker.calls);
    try testing.expectEqual(first.glyph, fonts.glyphOf(gb, &line, 'x').glyph);
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "w", 1);
    try testing.expectEqual(@as(u32, 1), litCount(&surface));
    try testing.expect(pixelAt(&surface, 2, 4) != 0);

    // An answer that cannot be drawn from - another kind than the
    // image's, rows shorter than their pixels, rows past what was
    // written - is kept as no glyph.
    for ("kpz") |*refused| {
        const before = maker.calls;
        try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, @ptrCast(refused), 1));
        try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, @ptrCast(refused), 1));
        try testing.expectEqual(before + 1, maker.calls);
    }

    // A glyph by its number in the font is kept apart from the
    // character of the same value, and one the font has not is null.
    try testing.expectEqual(@as(i16, 9), fonts.glyphByNumber(gb, &line, 7).?.advance);
    try testing.expect(fonts.glyphByNumber(gb, &line, 'x') == null);
    try testing.expectEqual(@as(i16, 11), fonts.glyphOf(gb, &line, 'x').glyph.advance);
    try testing.expectEqual(@as(i16, 9), fonts.glyphByNumber(gb, &line, 7).?.advance);
    try testing.expect(fonts.glyphByNumber(gb, &line, 'x') == null);
    try testing.expect(fonts.glyphByNumber(gb, &line, 0x8000_0007) == null);
    try testing.expect(fonts.glyphByNumber(gb, &tall, 7) == null); // makes none
    try testing.expectEqual(@as(u32, 15), maker.calls);

    // While one task makes a glyph the store is its: another that wants
    // one made waits, and one that wants a glyph already kept reads it
    // without waiting.
    try testing.expectEqual(@as(i32, 2), base(gb).TextLength(rp, "t", 1));
    try testing.expect(maker.lock_was_held);
    try testing.expectEqual(@as(i32, 11), maker.read_while_making);
    try testing.expectEqual(@as(u32, 16), maker.calls);
    const store: *kept_glyphs.Store = @ptrCast(@alignCast(line.cache.?));
    try testing.expect(gb.sys_base.AttemptSemaphore(&store.lock)); // given back
    gb.sys_base.ReleaseSemaphore(&store.lock);

    // A font that makes glyphs behind one that makes none: asked when
    // the font before it has nothing.
    var head = fonts.TextFont{ .node = .{ .name = "head.font" }, .image = @ptrCast(&tall_font), .fallback = &line };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&head) }, .{} });
    try testing.expectEqual(@as(i32, 5), base(gb).TextLength(rp, "x", 1)); // its own
    try testing.expectEqual(@as(i32, 2), base(gb).TextLength(rp, "t", 1)); // made by line
    try testing.expectEqual(@as(u32, 16), maker.calls);

    // Off the list, what was kept is given back, and the font draws
    // from its image alone again. An open font is not taken off.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) }, .{} });
    const opened = base(gb).OpenFont(&.{ .name = "made.font", .y_size = 8 }).?;
    try testing.expectEqual(&line, opened);
    try testing.expect(!base(gb).RemFont(&line));
    try testing.expectEqual(@as(i32, 11), base(gb).TextLength(rp, "x", 1));
    base(gb).CloseFont(opened);
    try testing.expect(base(gb).RemFont(&line));
    try testing.expect(line.cache == null);
    try testing.expectEqual(@as(i32, 5), base(gb).TextLength(rp, "x", 1));
    try testing.expectEqual(@as(u32, 16), maker.calls);

    // Added again it starts with nothing kept.
    try testing.expect(base(gb).AddFont(&line));
    try testing.expectEqual(@as(u32, 0), kept_glyphs.countOf(&line));
    try testing.expectEqual(@as(i32, 11), base(gb).TextLength(rp, "x", 1));
    try testing.expectEqual(@as(u32, 17), maker.calls);
    try testing.expect(base(gb).AttemptRemFont(&line));
    try testing.expect(line.cache == null);

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

/// 8 rows, baseline 6, ink: the letters a made-up shaper lays out. Each
/// is one pixel on row 2 but 'e', two pixels on row 4; '?' is the
/// default.
const shape_spec = fontimage.Spec{
    .height = 8,
    .baseline = 6,
    .x_size = 8,
    .default_char = '?',
    .glyphs = &.{
        testGlyph('?', 8, 0, 0, 8, 1, &.{0xFF}),
        testGlyph('A', 8, 0, 2, 1, 1, &.{0x80}),
        testGlyph('L', 8, 0, 2, 1, 1, &.{0x80}),
        testGlyph('V', 8, 0, 2, 1, 1, &.{0x80}),
        testGlyph('e', 6, 0, 4, 2, 1, &.{0xC0}),
        testGlyph('f', 5, 0, 2, 1, 1, &.{0x80}),
        testGlyph('i', 3, 0, 2, 1, 1, &.{0x80}),
        testGlyph('m', 8, 0, 2, 1, 1, &.{0x80}),
    },
};
const shape_font: [fontimage.imageSize(shape_spec)]u8 align(4) = fontimage.build(shape_spec);

/// A font's two hooks for the shaping test. The shaper: 'A' before 'V'
/// is two columns narrower; an acute (U+0301) is glyph 20 on the letter
/// before it, four columns back and two rows up, and 'é' is 'e' and
/// that glyph; "fi" is glyph 30; 'm' is twelve 'i'; 'L' cannot be
/// shaped the first time; the consonants U+0915 and U+0937 are five
/// columns each, the virama U+094D two, the non-joiner none; anything
/// else it does not know is glyph 0. Shaped from right to left, its
/// glyphs come as they are drawn, the clusters turned round, as a real
/// shaper's do. The maker has glyphs 20 and 30, and of characters those
/// four.
const Shaper = struct {
    calls: u32 = 0,
    later: u32 = 0,
    /// The direction the last request named.
    direction: u32 = 99,

    fn shape(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        _ = object;
        const shaper: *Shaper = @ptrCast(@alignCast(hook.data.?));
        const request: *graphics.ShapeRequest = @ptrCast(@alignCast(message.?));
        shaper.calls += 1;
        shaper.direction = request.direction;
        const text = request.text[0..request.length];
        const by_number = graphics.GLYPHREQ_NUMBER;
        var made: u32 = 0;
        var at: usize = 0;
        while (at < text.len) {
            const here: u32 = @intCast(at);
            const code = sdk.utility.utf8.next(text, &at);
            switch (code) {
                'A' => put(request, &made, .{ .which = 'A', .cluster = here, .advance = if (at < text.len and text[at] == 'V') 6 else 8 }),
                'V' => put(request, &made, .{ .which = 'V', .cluster = here, .advance = 8 }),
                'e' => put(request, &made, .{ .which = 'e', .cluster = here, .advance = 6 }),
                'i' => put(request, &made, .{ .which = 'i', .cluster = here, .advance = 3 }),
                // Named by its own byte: the cluster is its letter's all the same.
                0x301 => put(request, &made, .{ .which = 20, .flags = by_number, .cluster = here, .advance = 0, .x = -4, .y = 2 }),
                0xE9 => {
                    put(request, &made, .{ .which = 'e', .cluster = here, .advance = 6 });
                    put(request, &made, .{ .which = 20, .flags = by_number, .cluster = here, .advance = 0, .x = -4, .y = 2 });
                },
                'f' => if (at < text.len and text[at] == 'i') {
                    at += 1;
                    put(request, &made, .{ .which = 30, .flags = by_number, .cluster = here, .advance = 7 });
                } else put(request, &made, .{ .which = 'f', .cluster = here, .advance = 5 }),
                'm' => for (0..12) |_| put(request, &made, .{ .which = 'i', .cluster = here, .advance = 3 }),
                0x915, 0x937 => put(request, &made, .{ .which = code, .cluster = here, .advance = 5 }),
                0x94D => put(request, &made, .{ .which = code, .cluster = here, .advance = 2 }),
                0x200C => put(request, &made, .{ .which = code, .cluster = here, .advance = 0 }),
                'L' => {
                    shaper.later += 1;
                    if (shaper.later == 1) return graphics.SHAPE_LATER;
                    put(request, &made, .{ .which = 'L', .cluster = here, .advance = 8 });
                },
                else => put(request, &made, .{ .which = 0, .flags = by_number, .cluster = here, .advance = 8 }),
            }
        }
        request.count = made;
        if (made > request.room) return graphics.SHAPE_ROOM;
        if (request.direction == graphics.TEXTDIR_RIGHT_TO_LEFT) turnClusters(request.glyphs[0..made]);
        return graphics.SHAPE_OK;
    }

    /// The glyphs' clusters in the other order, each one's glyphs in
    /// theirs.
    fn turnClusters(glyphs: []graphics.PlacedGlyph) void {
        std.mem.reverse(graphics.PlacedGlyph, glyphs);
        var at: usize = 0;
        while (at < glyphs.len) {
            var end = at + 1;
            while (end < glyphs.len and glyphs[end].cluster == glyphs[at].cluster) end += 1;
            std.mem.reverse(graphics.PlacedGlyph, glyphs[at..end]);
            at = end;
        }
    }

    fn put(request: *graphics.ShapeRequest, made: *u32, glyph: graphics.PlacedGlyph) void {
        if (made.* < request.room) request.glyphs[made.*] = glyph;
        made.* += 1;
    }

    fn make(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        _ = hook;
        _ = object;
        const request: *graphics.GlyphRequest = @ptrCast(@alignCast(message.?));
        request.kind = .mono1;
        // The mark: a pixel on row 3. The ligature: two on row 2. The
        // characters: a pixel on row 2.
        const by_number = request.flags & graphics.GLYPHREQ_NUMBER != 0;
        const bits: u8, const width: u16, const top: i16, const advance: i16 = if (by_number) switch (request.which) {
            20 => .{ 0x80, 1, 3, 4 },
            30 => .{ 0xC0, 2, 2, 7 },
            else => return graphics.GLYPH_NONE,
        } else switch (request.which) {
            0x915, 0x937 => .{ 0x80, 1, 2, 5 },
            0x94D => .{ 0x80, 1, 2, 2 },
            0x200C => .{ 0x80, 1, 2, 0 },
            else => return graphics.GLYPH_NONE,
        };
        request.size = 1;
        if (request.room < 1) return graphics.GLYPH_ROOM;
        request.pixels[0] = bits;
        request.glyph = .{ .width = width, .rows = 1, .top = top, .advance = advance, .pitch = 1 };
        return graphics.GLYPH_OK;
    }
};

test "a font's shape hook: text is drawn, measured and fitted as the glyphs it lays out" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var shaper = Shaper{};
    var shape_hook = sdk.utility.Hook{ .entry = &Shaper.shape, .data = &shaper };
    var make_hook = sdk.utility.Hook{ .entry = &Shaper.make, .data = &shaper };
    var tall = fonts.TextFont{ .node = .{ .name = "tall.font" }, .image = @ptrCast(&tall_font) };
    var line = fonts.TextFont{ .node = .{ .name = "shaped.font" }, .image = @ptrCast(&shape_font), .fallback = &tall, .render = &make_hook, .shape = &shape_hook };
    try testing.expect(base(gb).AddFont(&line));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) }, .{} });
    var point: graphics.Point = .{};
    const ask_point = [_]TagItem{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&point) }, .{} };
    var room: graphics.TextExtent = .{};

    // A kerned pair: the advance is the shaper's, not the image's, in
    // the length, the extent and where the point is left - and one
    // call lays a text out.
    try testing.expectEqual(@as(i32, 14), base(gb).TextLength(rp, "AV", 2));
    try testing.expectEqual(@as(u32, 1), shaper.calls);
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "A", 1));
    base(gb).TextExtent(rp, "AV", 2, &room);
    try testing.expectEqual(@as(i32, 14), room.width);
    try testing.expectEqual(@as(i32, 0), room.extent.min_x);
    try testing.expectEqual(@as(i32, 14), room.extent.max_x);
    // The line's top is row 4: each letter its pixel on row 6.
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "AV", 2);
    base(gb).GetRPAttrs(rp, &ask_point);
    try testing.expectEqual(@as(i32, 16), point.x);
    try testing.expectEqual(@as(i32, 10), point.y);
    try testing.expectEqual(@as(u32, 2), litCount(&surface));
    try testing.expect(pixelAt(&surface, 2, 6) != 0 and pixelAt(&surface, 8, 6) != 0);

    // A mark on its letter: a glyph by its number, made by the font,
    // put where the shaper says and moving the point no further. Bold
    // widens the letter, not the mark.
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "e\xCC\x81", 3);
    base(gb).GetRPAttrs(rp, &ask_point);
    try testing.expectEqual(@as(i32, 8), point.x);
    try testing.expectEqual(@as(u32, 3), litCount(&surface));
    try testing.expect(pixelAt(&surface, 2, 8) != 0 and pixelAt(&surface, 3, 8) != 0);
    try testing.expect(pixelAt(&surface, 4, 5) != 0);
    try testing.expectEqual(@as(i32, 6), base(gb).TextLength(rp, "e\xCC\x81", 3));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FSF_BOLD }, .{} });
    try testing.expectEqual(@as(i32, 7), base(gb).TextLength(rp, "e\xCC\x81", 3));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FS_NORMAL }, .{} });

    // One character the image lacks, shaped into two glyphs the font
    // has: drawn by this font, as the letter and its mark.
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "\xC3\xA9", 2);
    try testing.expectEqual(@as(u32, 3), litCount(&surface));
    try testing.expect(pixelAt(&surface, 2, 8) != 0 and pixelAt(&surface, 4, 5) != 0);
    try testing.expectEqual(@as(i32, 6), base(gb).TextLength(rp, "\xC3\xA9", 2));

    // Two characters as one glyph. A place is before each of them: the
    // glyph's width split evenly.
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "fi", 2);
    try testing.expectEqual(@as(u32, 2), litCount(&surface));
    try testing.expect(pixelAt(&surface, 2, 6) != 0 and pixelAt(&surface, 3, 6) != 0);
    try testing.expectEqual(@as(i32, 13), base(gb).TextLength(rp, "fie", 3));
    for ([_]i32{ 0, 3, 7, 13, 13 }, [_]u32{ 0, 1, 2, 3, 9 }) |x, offset| {
        try testing.expectEqual(x, base(gb).TextOffsetToX(rp, "fie", 3, offset));
    }
    for ([_]i32{ -5, 1, 2, 4, 5, 9, 10, 100 }, [_]u32{ 0, 0, 1, 1, 2, 2, 3, 3 }) |x, offset| {
        try testing.expectEqual(offset, base(gb).TextXToOffset(rp, "fie", 3, x));
    }

    // No place is between a letter and its mark: the place before the
    // mark is the one after both, and a column never answers its byte.
    try testing.expectEqual(@as(i32, 6), base(gb).TextOffsetToX(rp, "e\xCC\x81V", 4, 1));
    try testing.expectEqual(@as(i32, 6), base(gb).TextOffsetToX(rp, "e\xCC\x81V", 4, 3));
    try testing.expectEqual(@as(i32, 14), base(gb).TextOffsetToX(rp, "e\xCC\x81V", 4, 4));
    try testing.expectEqual(@as(u32, 0), base(gb).TextXToOffset(rp, "e\xCC\x81V", 4, 2));
    try testing.expectEqual(@as(u32, 3), base(gb).TextXToOffset(rp, "e\xCC\x81V", 4, 4));
    try testing.expectEqual(@as(u32, 4), base(gb).TextXToOffset(rp, "e\xCC\x81V", 4, 11));

    // Two consonants a virama joins are one cluster, whichever byte a
    // glyph of it names: no place is inside it, no column answers a
    // byte of it but its first, and it fits whole or not at all.
    const conjunct = "\u{0915}\u{094D}\u{0937}e";
    try testing.expectEqual(@as(i32, 18), base(gb).TextLength(rp, conjunct, 10));
    for ([_]u32{ 3, 6, 9 }) |offset| try testing.expectEqual(@as(i32, 12), base(gb).TextOffsetToX(rp, conjunct, 10, offset));
    for ([_]i32{ 0, 5 }) |x| try testing.expectEqual(@as(u32, 0), base(gb).TextXToOffset(rp, conjunct, 10, x));
    for ([_]i32{ 6, 14 }) |x| try testing.expectEqual(@as(u32, 9), base(gb).TextXToOffset(rp, conjunct, 10, x));
    try testing.expectEqual(@as(u32, 10), base(gb).TextXToOffset(rp, conjunct, 10, 15));
    try testing.expectEqual(@as(u32, 0), base(gb).TextFit(rp, conjunct, 10, &room, null, graphics.TEXT_FORWARD, 11, 0));
    try testing.expectEqual(@as(u32, 9), base(gb).TextFit(rp, conjunct, 10, &room, null, graphics.TEXT_FORWARD, 17, 0));
    try testing.expectEqual(@as(i32, 12), room.width);
    try testing.expectEqual(@as(u32, 1), base(gb).TextFit(rp, conjunct.ptr + 9, 10, &room, null, graphics.TEXT_BACKWARD, 17, 0));
    try testing.expectEqual(@as(u32, 10), base(gb).TextFit(rp, conjunct.ptr + 9, 10, &room, null, graphics.TEXT_BACKWARD, 18, 0));
    // A virama with a non-joiner behind it joins nothing: two clusters.
    const parted = "\u{0915}\u{094D}\u{200C}\u{0937}";
    try testing.expectEqual(@as(u32, 9), base(gb).TextFit(rp, parted, 12, &room, null, graphics.TEXT_FORWARD, 11, 0));

    // A character of a fallback font is a stretch of its own: the font
    // shapes what is before it and what is after it apart, and the
    // fallback's glyph stands on the line's baseline.
    var calls = shaper.calls;
    try testing.expectEqual(@as(i32, 8 + 6 + 8), base(gb).TextLength(rp, "AoV", 3));
    try testing.expectEqual(calls + 2, shaper.calls);
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "AoV", 3);
    try testing.expectEqual(@as(u32, 3), litCount(&surface));
    try testing.expect(pixelAt(&surface, 2, 6) != 0 and pixelAt(&surface, 10, 4) != 0 and pixelAt(&surface, 16, 6) != 0);

    // A character no font has is the default character, and a letter
    // with a mark the shaper has no form of is its base letter: neither
    // is handed to the shaper as part of a text.
    try testing.expectEqual(@as(i32, 8 + 8 + 8), base(gb).TextLength(rp, "AqV", 3));
    try testing.expectEqual(@as(i32, 6), base(gb).TextLength(rp, "\xC3\xA8", 2));

    // More glyphs than there was room for: asked once more, with room.
    calls = shaper.calls;
    try testing.expectEqual(@as(i32, 12 * 3), base(gb).TextLength(rp, "m", 1));
    try testing.expectEqual(calls + 2, shaper.calls);

    // A text that cannot be shaped this time is a glyph a character,
    // and shaped the next time.
    try testing.expectEqual(@as(i32, 8 + 8 + 8), base(gb).TextLength(rp, "AVL", 3));
    try testing.expectEqual(@as(i32, 6 + 8 + 8), base(gb).TextLength(rp, "AVL", 3));

    // What fits is what fits shaped by itself: "AVA" is 20 wide inside
    // the text and 22 alone, where its last letter has no 'V' after it.
    const pairs = "AVAVAV";
    try testing.expectEqual(@as(i32, 42), base(gb).TextLength(rp, pairs, 6));
    try testing.expectEqual(@as(u32, 2), base(gb).TextFit(rp, pairs, 6, &room, null, graphics.TEXT_FORWARD, 20, 0));
    try testing.expectEqual(@as(i32, 14), room.width);
    try testing.expectEqual(@as(i32, 8), room.height);
    try testing.expectEqual(@as(u32, 6), base(gb).TextFit(rp, pairs, 6, &room, null, graphics.TEXT_FORWARD, 100, 0));
    try testing.expectEqual(@as(i32, 42), room.width);
    try testing.expectEqual(@as(u32, 0), base(gb).TextFit(rp, pairs, 6, &room, null, graphics.TEXT_FORWARD, 5, 0));
    try testing.expectEqual(@as(u32, 2), base(gb).TextFit(rp, pairs.ptr + 5, 6, &room, null, graphics.TEXT_BACKWARD, 16, 0));
    try testing.expectEqual(@as(i32, 14), room.width);
    try testing.expectEqual(@as(u32, 6), base(gb).TextFit(rp, pairs.ptr + 5, 6, &room, null, graphics.TEXT_BACKWARD, 0, 0));

    // The direction is the RastPort's: left to right until it is set,
    // and only a direction there is taken.
    var direction: u32 = 99;
    const ask_direction = [_]TagItem{ .{ .tag = graphics.RPTAG_TextDirection, .data = @intFromPtr(&direction) }, .{} };
    base(gb).GetRPAttrs(rp, &ask_direction);
    try testing.expectEqual(graphics.TEXTDIR_LEFT_TO_RIGHT, direction);
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_RIGHT_TO_LEFT }, .{} });
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextDirection, .data = 7 }, .{} });
    base(gb).GetRPAttrs(rp, &ask_direction);
    try testing.expectEqual(graphics.TEXTDIR_RIGHT_TO_LEFT, direction);
    // A text read from right to left is shaped so - "AV" anew, the line
    // kept of it from left to right another -, drawn from the point
    // leftwards, its first letter the rightmost, and measured, fitted and
    // its places counted from its right end.
    shaper.direction = 99;
    try testing.expectEqual(@as(i32, 14), base(gb).TextLength(rp, "AV", 2));
    try testing.expectEqual(graphics.TEXTDIR_RIGHT_TO_LEFT, shaper.direction);
    base(gb).TextExtent(rp, "AV", 2, &room);
    try testing.expectEqual(@as(i32, 14), room.width);
    try testing.expectEqual(@as(i32, -14), room.extent.min_x);
    try testing.expectEqual(@as(i32, 0), room.extent.max_x);
    @memset(&pixels, 0);
    base(gb).Move(rp, 40, 10);
    base(gb).Text(rp, "AV", 2);
    base(gb).GetRPAttrs(rp, &ask_point);
    try testing.expectEqual(@as(i32, 26), point.x);
    try testing.expectEqual(@as(u32, 2), litCount(&surface));
    // The 'V' at the left, the 'A' - narrower before the 'V' - right of it.
    try testing.expect(pixelAt(&surface, 26, 6) != 0 and pixelAt(&surface, 34, 6) != 0);
    for ([_]i32{ 0, 6, 14, 14 }, [_]u32{ 0, 1, 2, 5 }) |x, offset| {
        try testing.expectEqual(x, base(gb).TextOffsetToX(rp, "AV", 2, offset));
    }
    for ([_]i32{ -2, 2, 4, 9, 11, 30 }, [_]u32{ 0, 0, 1, 1, 2, 2 }) |x, offset| {
        try testing.expectEqual(offset, base(gb).TextXToOffset(rp, "AV", 2, x));
    }
    try testing.expectEqual(@as(u32, 2), base(gb).TextFit(rp, pairs, 6, &room, null, graphics.TEXT_FORWARD, 20, 0));
    try testing.expectEqual(@as(i32, 14), room.width);
    try testing.expectEqual(@as(i32, 0), room.extent.max_x);
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_LEFT_TO_RIGHT }, .{} });
    const leftward = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_RIGHT_TO_LEFT },
        .{},
    };
    const other = base(gb).CreateRastPortTagList(&leftward) orelse return error.NoRastPort;
    base(gb).GetRPAttrs(other, &ask_direction);
    try testing.expectEqual(graphics.TEXTDIR_RIGHT_TO_LEFT, direction);

    // Without a font there is no place, and it says so.
    var why: i32 = 0;
    const ask_why = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&why) }, .{} };
    try testing.expectEqual(@as(i32, 0), base(gb).TextOffsetToX(other, "AV", 2, 1));
    base(gb).GetRPAttrs(other, &ask_why);
    try testing.expectEqual(graphics.GERR_NO_FONT, why);
    try testing.expectEqual(@as(u32, 0), base(gb).TextXToOffset(other, "AV", 2, 9));
    base(gb).GetRPAttrs(other, &ask_why);
    try testing.expectEqual(graphics.GERR_NO_FONT, why);

    // A font that shapes nothing: every character a place of its own,
    // by its advance, and no shaper is asked.
    var plain = fonts.TextFont{ .node = .{ .name = "plain.font" }, .image = @ptrCast(&list_font) };
    base(gb).SetRPAttrs(other, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&plain) }, .{} });
    calls = shaper.calls;
    try testing.expectEqual(@as(i32, 16), base(gb).TextOffsetToX(other, "abab", 4, 2));
    try testing.expectEqual(@as(i32, 32), base(gb).TextOffsetToX(other, "abab", 4, 9));
    for ([_]i32{ -3, 3, 4, 11, 12, 99 }, [_]u32{ 0, 0, 1, 1, 2, 4 }) |x, offset| {
        try testing.expectEqual(offset, base(gb).TextXToOffset(other, "abab", 4, x));
    }
    try testing.expectEqual(calls, shaper.calls);

    try testing.expect(base(gb).RemFont(&line));
    base(gb).FreeRastPort(other);
    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

test "revision 68: a text shaped with the text around it - kerned and joined across the cut, only its own clusters counted and drawn" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    var shaper = Shaper{};
    var shape_hook = sdk.utility.Hook{ .entry = &Shaper.shape, .data = &shaper };
    var make_hook = sdk.utility.Hook{ .entry = &Shaper.make, .data = &shaper };
    var tall = fonts.TextFont{ .node = .{ .name = "tall.font" }, .image = @ptrCast(&tall_font) };
    var line = fonts.TextFont{ .node = .{ .name = "shaped.font" }, .image = @ptrCast(&shape_font), .fallback = &tall, .render = &make_hook, .shape = &shape_hook };
    try testing.expect(base(gb).AddFont(&line));
    // A V after the text: its A kerned with it, as in "AV".
    var around = graphics.TextContext{ .after = "V", .after_len = 1 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) },
        .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&around) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    // A copy is kept: the caller's may change.
    around = .{};
    var told: graphics.TextContext = .{};
    base(gb).GetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&told) }, .{} });
    try testing.expectEqual(@as(u32, 1), told.after_len);
    try testing.expectEqual(@as(u8, 'V'), told.after.?[0]);
    try testing.expectEqual(@as(u32, 0), told.before_len);

    try testing.expectEqual(@as(i32, 6), base(gb).TextLength(rp, "A", 1));
    try testing.expectEqual(@as(i32, 6 * 64), base(gb).TextLength64(rp, "A", 1));
    var room: graphics.TextExtent = .{};
    base(gb).TextExtent(rp, "AA", 2, &room);
    try testing.expectEqual(@as(i32, 14), room.width);
    try testing.expectEqual(@as(i32, 8), base(gb).TextOffsetToX(rp, "AA", 2, 1));
    try testing.expectEqual(@as(i32, 14), base(gb).TextOffsetToX(rp, "AA", 2, 2));
    try testing.expectEqual(@as(u32, 2), base(gb).TextXToOffset(rp, "AA", 2, 13));
    // What fits is counted as the whole has it: "AVA" takes 20 before a
    // V, 22 alone.
    try testing.expectEqual(@as(u32, 3), base(gb).TextFit(rp, "AVA", 3, &room, null, graphics.TEXT_FORWARD, 20, 0));
    try testing.expectEqual(@as(i32, 20), room.width);
    try testing.expectEqual(@as(u32, 2), base(gb).TextFit(rp, "AVA", 3, &room, null, graphics.TEXT_FORWARD, 19, 0));
    try testing.expectEqual(@as(i32, 14), room.width);
    // Drawn: the A alone, and the point moved by its kerned advance.
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "A", 1);
    var point: graphics.Point = .{};
    base(gb).GetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&point) }, .{} });
    try testing.expectEqual(@as(i32, 8), point.x);
    try testing.expectEqual(@as(u32, 1), litCount(&surface));
    // Read from right to left the same: the A is before the V.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_RIGHT_TO_LEFT }, .{} });
    try testing.expectEqual(@as(i32, 6), base(gb).TextLength(rp, "A", 1));
    try testing.expectEqual(@as(i32, 14), base(gb).TextLength(rp, "AA", 2));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_LEFT_TO_RIGHT }, .{} });

    // A ligature across the cut is the side's its first character is
    // on: "f" before an "i" is the whole glyph, the "i" after an "f"
    // nothing.
    around = .{ .after = "i", .after_len = 1 };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&around) }, .{} });
    try testing.expectEqual(@as(i32, 7), base(gb).TextLength(rp, "f", 1));
    around = .{ .before = "f", .before_len = 1 };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&around) }, .{} });
    try testing.expectEqual(@as(i32, 0), base(gb).TextLength(rp, "i", 1));
    try testing.expectEqual(@as(i32, 6), base(gb).TextLength(rp, "ie", 2));
    @memset(&pixels, 0);
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "i", 1);
    try testing.expectEqual(@as(u32, 0), litCount(&surface));

    // None again: the text by itself. A side of some bytes without an
    // address is none.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextContext, .data = 0 }, .{} });
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "A", 1));
    around = .{ .after_len = 1 };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&around) }, .{} });
    base(gb).GetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&told) }, .{} });
    try testing.expectEqual(@as(u32, 0), told.after_len);
    try testing.expectEqual(@as(i32, 3), base(gb).TextLength(rp, "i", 1));

    try testing.expect(base(gb).RemFont(&line));
    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

/// 8 rows, baseline 6: '?', the default, four pixels on row 0; 'a' two
/// on row 4.
const mark_spec = fontimage.Spec{
    .height = 8,
    .baseline = 6,
    .x_size = 4,
    .default_char = '?',
    .glyphs = &.{
        testGlyph('?', 4, 0, 0, 4, 1, &.{0xF0}),
        testGlyph('a', 4, 0, 4, 2, 1, &.{0xC0}),
    },
};
const mark_font: [fontimage.imageSize(mark_spec)]u8 align(4) = fontimage.build(mark_spec);

test "revision 68: a font that shapes nothing sets its text the same with a context as without - read from right to left or spaced, a mark it begins with stays its own" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var plain = fonts.TextFont{ .node = .{ .name = "mark.font" }, .image = @ptrCast(&mark_font) };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&plain) }, .{} });
    // An "a" before a text that begins with U+0301: shaped as one, the
    // mark would go with the "a" before the cut, and nothing be drawn.
    const around = graphics.TextContext{ .before = "a", .before_len = 1 };
    const text = "\u{301}a";
    var glyphs: [8]graphics.TextGlyph = undefined;
    for ([_]bool{ true, false }) |rtl| {
        base(gb).SetRPAttrs(rp, &.{
            .{ .tag = graphics.RPTAG_TextDirection, .data = if (rtl) graphics.TEXTDIR_RIGHT_TO_LEFT else graphics.TEXTDIR_LEFT_TO_RIGHT },
            .{ .tag = graphics.RPTAG_LetterSpacing, .data = if (rtl) 0 else 2 * 64 },
            .{},
        });
        var alone: [4]i32 = undefined;
        var lit_alone: u32 = 0;
        for ([_]bool{ false, true }) |with| {
            base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextContext, .data = if (with) @intFromPtr(&around) else 0 }, .{} });
            var room: graphics.TextExtent = .{};
            base(gb).TextExtent(rp, text, text.len, &room);
            const got = [4]i32{
                base(gb).TextLength(rp, text, text.len),
                room.width,
                @intCast(base(gb).TextGlyphs(rp, text, text.len, &glyphs, glyphs.len)),
                base(gb).TextOffsetToX(rp, text, text.len, 2),
            };
            @memset(&pixels, 0);
            base(gb).Move(rp, 20, 10);
            base(gb).Text(rp, text, text.len);
            if (!with) {
                alone = got;
                lit_alone = litCount(&surface);
                try testing.expect(got[0] > 4 and lit_alone > 0);
            } else {
                try testing.expectEqual(alone, got);
                try testing.expectEqual(lit_alone, litCount(&surface));
                try testing.expectEqual(@as(u32, text.len), base(gb).TextFit(rp, text, text.len, &room, null, graphics.TEXT_FORWARD, alone[1], 0));
            }
        }
    }
    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

/// 8 rows, baseline 6: '(' a pixel at its left, ')' one at its right,
/// 'a' two pixels on row 4; '?' is the default.
const mirror_spec = fontimage.Spec{
    .height = 8,
    .baseline = 6,
    .x_size = 4,
    .default_char = '?',
    .glyphs = &.{
        testGlyph('?', 4, 0, 0, 4, 1, &.{0xF0}),
        testGlyph('(', 4, 0, 2, 1, 1, &.{0x80}),
        testGlyph(')', 4, 3, 2, 1, 1, &.{0x80}),
        testGlyph('a', 4, 0, 4, 2, 1, &.{0xC0}),
    },
};
const mirror_font: [fontimage.imageSize(mirror_spec)]u8 align(4) = fontimage.build(mirror_spec);

test "a text read from right to left: drawn from the point leftwards, a bracket as its mirror image" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_RIGHT_TO_LEFT },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var plain = fonts.TextFont{ .node = .{ .name = "mirror.font" }, .image = @ptrCast(&mirror_font) };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&plain) }, .{} });
    var point: graphics.Point = .{};
    const ask_point = [_]TagItem{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&point) }, .{} };

    // "a(": the 'a' at the right, the bracket left of it drawn as ')' -
    // its pixel at its right -, and the point at the left end.
    base(gb).Move(rp, 20, 10);
    base(gb).Text(rp, "a(", 2);
    base(gb).GetRPAttrs(rp, &ask_point);
    try testing.expectEqual(@as(i32, 12), point.x);
    try testing.expectEqual(@as(u32, 3), litCount(&surface));
    try testing.expect(pixelAt(&surface, 15, 6) != 0);
    try testing.expect(pixelAt(&surface, 16, 8) != 0 and pixelAt(&surface, 17, 8) != 0);
    // Measured, and its places counted, from the right end.
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "a(", 2));
    try testing.expectEqual(@as(i32, 4), base(gb).TextOffsetToX(rp, "a(", 2, 1));
    try testing.expectEqual(@as(u32, 1), base(gb).TextXToOffset(rp, "a(", 2, 5));
    var room: graphics.TextExtent = .{};
    base(gb).TextExtent(rp, "a(", 2, &room);
    try testing.expectEqual(@as(i32, -8), room.extent.min_x);
    try testing.expectEqual(@as(i32, 0), room.extent.max_x);
    // What fits is the text's start, the way it reads: the 'a'.
    try testing.expectEqual(@as(u32, 1), base(gb).TextFit(rp, "a(", 2, &room, null, graphics.TEXT_FORWARD, 6, 0));

    // One text after another goes on leftwards.
    @memset(&pixels, 0);
    base(gb).Move(rp, 20, 10);
    base(gb).Text(rp, "a", 1);
    base(gb).Text(rp, "(", 1);
    base(gb).GetRPAttrs(rp, &ask_point);
    try testing.expectEqual(@as(i32, 12), point.x);
    try testing.expect(pixelAt(&surface, 16, 8) != 0 and pixelAt(&surface, 15, 6) != 0);

    // Left to right, the bracket is itself again.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_LEFT_TO_RIGHT }, .{} });
    @memset(&pixels, 0);
    base(gb).Move(rp, 20, 10);
    base(gb).Text(rp, "(", 1);
    try testing.expect(pixelAt(&surface, 20, 6) != 0);
    try testing.expectEqual(@as(u32, 1), litCount(&surface));

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

test "revision 64: TextGlyphs - the glyphs Text draws a text with, their fonts and their places" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const rp = base(gb).CreateRastPortTagList(&.{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} }) orelse return error.NoRastPort;
    var why: i32 = 0;
    const ask_why = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&why) }, .{} };
    var glyphs: [8]graphics.TextGlyph = undefined;

    // No font: none, and it says so.
    try testing.expectEqual(@as(u32, 0), base(gb).TextGlyphs(rp, "ab", 2, &glyphs, glyphs.len));
    base(gb).GetRPAttrs(rp, &ask_why);
    try testing.expectEqual(graphics.GERR_NO_FONT, why);

    // A font that does not shape: a glyph a character, at the advances
    // added up; a character none of it has is the font's default.
    var plain = fonts.TextFont{ .node = .{ .name = "list.font" }, .image = @ptrCast(&list_font) };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&plain) }, .{} });
    try testing.expectEqual(@as(u32, 3), base(gb).TextGlyphs(rp, "abz", 3, &glyphs, glyphs.len));
    base(gb).GetRPAttrs(rp, &ask_why);
    try testing.expectEqual(graphics.GERR_OK, why);
    try testing.expectEqual(@as(u32, 'a'), glyphs[0].which);
    try testing.expectEqual(@as(i32, 0), glyphs[0].x);
    try testing.expectEqual(@as(u32, 'b'), glyphs[1].which);
    try testing.expectEqual(@as(i32, 8), glyphs[1].x);
    try testing.expectEqual(@as(u32, '?'), glyphs[2].which);
    try testing.expectEqual(@as(u32, 2), glyphs[2].cluster);
    try testing.expectEqual(@as(i32, 16), glyphs[2].x);
    try testing.expect(glyphs[2].font == &plain);

    // A font that shapes, with a fallback: a kerned pair, a ligature by
    // its number, and a letter only the fallback has, of the fallback.
    var shaper = Shaper{};
    var shape_hook = sdk.utility.Hook{ .entry = &Shaper.shape, .data = &shaper };
    var make_hook = sdk.utility.Hook{ .entry = &Shaper.make, .data = &shaper };
    var tall = fonts.TextFont{ .node = .{ .name = "tall.font" }, .image = @ptrCast(&tall_font) };
    var line = fonts.TextFont{ .node = .{ .name = "shaped.font" }, .image = @ptrCast(&shape_font), .fallback = &tall, .render = &make_hook, .shape = &shape_hook };
    try testing.expect(base(gb).AddFont(&line));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) }, .{} });
    // How many there are, asked with no room.
    try testing.expectEqual(@as(u32, 4), base(gb).TextGlyphs(rp, "AVfio", 5, null, 0));
    try testing.expectEqual(@as(u32, 4), base(gb).TextGlyphs(rp, "AVfio", 5, &glyphs, glyphs.len));
    const expected = [_]struct { which: u32, flags: u32, cluster: u32, x: i32, tall: bool }{
        .{ .which = 'A', .flags = 0, .cluster = 0, .x = 0, .tall = false },
        .{ .which = 'V', .flags = 0, .cluster = 1, .x = 6, .tall = false },
        .{ .which = 30, .flags = graphics.GLYPHREQ_NUMBER, .cluster = 2, .x = 14, .tall = false },
        .{ .which = 'o', .flags = 0, .cluster = 4, .x = 21, .tall = true },
    };
    for (expected, glyphs[0..4]) |e, g| {
        try testing.expectEqual(e.which, g.which);
        try testing.expectEqual(e.flags, g.flags);
        try testing.expectEqual(e.cluster, g.cluster);
        try testing.expectEqual(e.x, g.x);
        try testing.expectEqual(@as(i32, 0), g.y);
        try testing.expect(g.font == if (e.tall) &tall else &line);
    }
    // The last glyph where Text's point is before it.
    try testing.expectEqual(base(gb).TextOffsetToX(rp, "AVfio", 5, 4), glyphs[3].x);
    // As much as there is room for, the answer all the same.
    glyphs[1].which = 0;
    try testing.expectEqual(@as(u32, 4), base(gb).TextGlyphs(rp, "AVfio", 5, &glyphs, 1));
    try testing.expectEqual(@as(u32, 0), glyphs[1].which);
    // Spacing after each cluster: a pixel after each.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_LetterSpacing, .data = 64 }, .{} });
    try testing.expectEqual(@as(u32, 4), base(gb).TextGlyphs(rp, "AVfio", 5, &glyphs, glyphs.len));
    try testing.expectEqual(@as(i32, 7), glyphs[1].x);
    try testing.expectEqual(@as(i32, 16), glyphs[2].x);
    try testing.expectEqual(@as(i32, 24), glyphs[3].x);
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_LetterSpacing, .data = 0 }, .{} });
    // A mark on its letter: two rows up, four columns back from where
    // the letter ends.
    try testing.expectEqual(@as(u32, 2), base(gb).TextGlyphs(rp, "\u{e9}", 2, &glyphs, glyphs.len));
    try testing.expectEqual(@as(u32, 'e'), glyphs[0].which);
    try testing.expectEqual(@as(u32, 20), glyphs[1].which);
    try testing.expectEqual(@as(i32, 2), glyphs[1].x);
    try testing.expectEqual(@as(i32, 2), glyphs[1].y);

    // Read from right to left: from the text's left end, left of the
    // point - the bracket, drawn as its mirror image, first.
    var mirror = fonts.TextFont{ .node = .{ .name = "mirror.font" }, .image = @ptrCast(&mirror_font) };
    base(gb).SetRPAttrs(rp, &.{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&mirror) },
        .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_RIGHT_TO_LEFT },
        .{},
    });
    try testing.expectEqual(@as(u32, 2), base(gb).TextGlyphs(rp, "a(", 2, &glyphs, glyphs.len));
    try testing.expectEqual(@as(u32, ')'), glyphs[0].which);
    try testing.expectEqual(@as(u32, 1), glyphs[0].cluster);
    try testing.expectEqual(@as(i32, -8), glyphs[0].x);
    try testing.expectEqual(@as(u32, 'a'), glyphs[1].which);
    try testing.expectEqual(@as(i32, -4), glyphs[1].x);

    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&plain) }, .{} });
    try testing.expect(base(gb).RemFont(&line));
    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

/// The shaper's glyphs, but U+0915 cannot be made the first time it is
/// asked for.
const Missing = struct {
    left: u32 = 1,

    fn make(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        const missing: *Missing = @ptrCast(@alignCast(hook.data.?));
        const request: *graphics.GlyphRequest = @ptrCast(@alignCast(message.?));
        if (request.flags & graphics.GLYPHREQ_NUMBER == 0 and request.which == 0x915 and missing.left != 0) {
            missing.left -= 1;
            return graphics.GLYPH_LATER;
        }
        return Shaper.make(hook, object, message);
    }
};

/// 8 rows, baseline 6, ink, for the tests of columns: 'a' a pixel on row
/// 2, 'b' on row 4; the ideograph 漢 (U), the ideographic comma (Tu),
/// the long vowel mark (Tr) and the angle bracket (Tr) a pixel on row
/// 2, 5, 3 and 3. Each 8 across.
const column_spec = fontimage.Spec{
    .height = 8,
    .baseline = 6,
    .x_size = 8,
    .default_char = '?',
    .glyphs = &.{
        testGlyph('?', 8, 0, 0, 8, 1, &.{0xFF}),
        testGlyph('a', 8, 0, 2, 1, 1, &.{0x80}),
        testGlyph('b', 8, 0, 4, 1, 1, &.{0x80}),
        testGlyph(0x3001, 8, 0, 5, 1, 1, &.{0x80}),
        testGlyph(0x3008, 8, 0, 3, 1, 1, &.{0x80}),
        testGlyph(0x30FC, 8, 0, 3, 1, 1, &.{0x80}),
        testGlyph(0x6F22, 8, 0, 2, 1, 1, &.{0x80}),
    },
};
const column_font: [fontimage.imageSize(column_spec)]u8 align(4) = fontimage.build(column_spec);

/// A font's hooks for the tests of columns. Across, every character is
/// its own glyph, 8 columns on. Down a column (`TEXTDIR_TOP_TO_BOTTOM`)
/// every one is 10 rows on, its origin 4 columns left of the middle
/// line and 7 rows below its place's top; the ideographic comma and the
/// long vowel mark become the glyphs 40 and 41, their forms for a
/// column, which the maker draws a pixel on row 1. With `no_columns` it
/// shapes no column, as a hook whose shaper cannot.
const ColumnShaper = struct {
    calls: u32 = 0,
    /// The directions asked for, a bit each.
    asked: u32 = 0,
    no_columns: bool = false,

    fn shape(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        _ = object;
        const shaper: *ColumnShaper = @ptrCast(@alignCast(hook.data.?));
        const request: *graphics.ShapeRequest = @ptrCast(@alignCast(message.?));
        shaper.calls += 1;
        shaper.asked |= @as(u32, 1) << @intCast(@min(request.direction, 31));
        const down = request.direction == graphics.TEXTDIR_TOP_TO_BOTTOM;
        if (down and shaper.no_columns) return graphics.SHAPE_LATER;
        const text = request.text[0..request.length];
        var made: u32 = 0;
        var at: usize = 0;
        while (at < text.len) {
            const here: u32 = @intCast(at);
            const code = sdk.utility.utf8.next(text, &at);
            var glyph = graphics.PlacedGlyph{ .which = code, .cluster = here, .advance = 8 };
            if (down) {
                glyph.advance = 10;
                glyph.x = -4;
                glyph.y = -7;
                switch (code) {
                    0x3001 => glyph = .{ .which = 40, .flags = graphics.GLYPHREQ_NUMBER, .cluster = here, .advance = 10, .x = -4, .y = -7 },
                    0x30FC => glyph = .{ .which = 41, .flags = graphics.GLYPHREQ_NUMBER, .cluster = here, .advance = 10, .x = -4, .y = -7 },
                    else => {},
                }
            }
            Shaper.put(request, &made, glyph);
        }
        request.count = made;
        if (made > request.room) return graphics.SHAPE_ROOM;
        if (request.direction == graphics.TEXTDIR_RIGHT_TO_LEFT) Shaper.turnClusters(request.glyphs[0..made]);
        return graphics.SHAPE_OK;
    }

    fn make(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        _ = hook;
        _ = object;
        const request: *graphics.GlyphRequest = @ptrCast(@alignCast(message.?));
        if (request.flags & graphics.GLYPHREQ_NUMBER == 0 or (request.which != 40 and request.which != 41)) return graphics.GLYPH_NONE;
        request.kind = .mono1;
        request.size = 1;
        if (request.room < 1) return graphics.GLYPH_ROOM;
        request.pixels[0] = 0x80;
        request.glyph = .{ .width = 1, .rows = 1, .top = 1, .advance = 8, .pitch = 1 };
        return graphics.GLYPH_OK;
    }
};

/// The pixels of a 64 by 32 rgb565 surface that are lit, as (x, y).
fn litPixels(surface: *const rtg.Surface, out: [][2]u32) usize {
    var n: usize = 0;
    for (0..surface.height) |y| {
        for (0..surface.width) |x| {
            if (pixelAt(surface, @intCast(x), @intCast(y)) == 0) continue;
            if (n < out.len) out[n] = .{ @intCast(x), @intCast(y) };
            n += 1;
        }
    }
    return n;
}

test "revision 65: RPTAG_TextOrientation - set, read, made with; another value not taken" {
    const gb = try setUp();
    defer kexec.deinit();
    try testing.expect(gb.lib.revision >= 65);
    var pixels: [8 * 8 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 8, .height = 8, .pitch = 16, .size_bytes = pixels.len, .format = .rgb565 };
    var orientation: u32 = 99;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_TextOrientation, .data = @intFromPtr(&orientation) }, .{} };
    const rp = base(gb).CreateRastPortTagList(&.{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} }) orelse return error.NoRastPort;
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(graphics.TEXTORIENT_HORIZONTAL, orientation);
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_SIDEWAYS_LEFT }, .{} });
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(graphics.TEXTORIENT_SIDEWAYS_LEFT, orientation);
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextOrientation, .data = 5 }, .{} });
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(graphics.TEXTORIENT_SIDEWAYS_LEFT, orientation);
    base(gb).FreeRastPort(rp);
    const made = base(gb).CreateRastPortTagList(&.{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_MIXED },
        .{},
    }) orelse return error.NoRastPort;
    base(gb).GetRPAttrs(made, &ask);
    try testing.expectEqual(graphics.TEXTORIENT_MIXED, orientation);
    base(gb).FreeRastPort(made);
    const other = base(gb).CreateRastPortTagList(&.{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = 9 },
        .{},
    }) orelse return error.NoRastPort;
    base(gb).GetRPAttrs(other, &ask);
    try testing.expectEqual(graphics.TEXTORIENT_HORIZONTAL, orientation);
    base(gb).FreeRastPort(other);
    try tearDown(gb);
}

test "revision 65: a text in a column - upright by the font's hook, turned with the line, a Tr character by the font's forms; measured, fitted and told along it" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const rp = base(gb).CreateRastPortTagList(&.{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{},
    }) orelse return error.NoRastPort;
    var shaper = ColumnShaper{};
    var shape_hook = sdk.utility.Hook{ .entry = &ColumnShaper.shape, .data = &shaper };
    var make_hook = sdk.utility.Hook{ .entry = &ColumnShaper.make, .data = &shaper };
    var line = fonts.TextFont{ .node = .{ .name = "column.font" }, .image = @ptrCast(&column_font), .render = &make_hook, .shape = &shape_hook };
    try testing.expect(base(gb).AddFont(&line));
    base(gb).SetRPAttrs(rp, &.{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_MIXED },
        .{},
    });
    var point: graphics.Point = .{};
    const ask_point = [_]TagItem{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&point) }, .{} };
    var lit: [8][2]u32 = undefined;
    const kan = "\u{6F22}";
    const text = kan ++ "ab";

    // The ideograph upright, shaped down the column, 10 rows; "ab"
    // turned, shaped across, 8 each.
    try testing.expectEqual(@as(i32, 26), base(gb).TextLength(rp, text, text.len));
    const down = @as(u32, 1) << graphics.TEXTDIR_TOP_TO_BOTTOM;
    const across = @as(u32, 1) << graphics.TEXTDIR_LEFT_TO_RIGHT;
    try testing.expectEqual(down | across, shaper.asked);

    // Drawn from the point on the middle line at (20, 2). The
    // ideograph's origin 4 left of it and 7 down: its pixel on row 2 of
    // its line at (16, 5). The line turned clockwise with its middle on
    // the middle line - the baseline 2 left of it, so the line's rows
    // from 4 left to 4 right -: 'a', 4 rows above the baseline, at 21,
    // 10 rows down; 'b', 2 above, at 19, 18 down. The point ends 26
    // rows down.
    base(gb).Move(rp, 20, 2);
    base(gb).Text(rp, text, text.len);
    base(gb).GetRPAttrs(rp, &ask_point);
    try testing.expectEqual(graphics.Point{ .x = 20, .y = 28 }, point);
    try testing.expectEqual(@as(usize, 3), litPixels(&surface, &lit));
    try testing.expectEqual([2]u32{ 16, 5 }, lit[0]);
    try testing.expectEqual([2]u32{ 21, 12 }, lit[1]);
    try testing.expectEqual([2]u32{ 19, 20 }, lit[2]);

    // Its extent: 26 along, as broad as the font, the line's rows from 4
    // left of the point to 4 right, down from it to its end.
    var room: graphics.TextExtent = .{};
    base(gb).TextExtent(rp, text, text.len, &room);
    try testing.expectEqual(graphics.TextExtent{ .width = 26, .height = 8, .extent = .{ .min_x = -4, .min_y = 0, .max_x = 4, .max_y = 26 } }, room);

    // Places along it, and what fits of it: the ideograph and 'a' do not
    // fit in 15 rows, the ideograph does.
    try testing.expectEqual(@as(i32, 10), base(gb).TextOffsetToX(rp, text, text.len, 3));
    try testing.expectEqual(@as(i32, 18), base(gb).TextOffsetToX(rp, text, text.len, 4));
    try testing.expectEqual(@as(u32, 3), base(gb).TextXToOffset(rp, text, text.len, 12));
    try testing.expectEqual(@as(u32, 4), base(gb).TextXToOffset(rp, text, text.len, 16));
    try testing.expectEqual(@as(u32, 3), base(gb).TextFit(rp, text, text.len, &room, null, graphics.TEXT_FORWARD, 15, 0));
    try testing.expectEqual(graphics.TextExtent{ .width = 10, .height = 8, .extent = .{ .min_x = -4, .min_y = 0, .max_x = 4, .max_y = 10 } }, room);
    // Too narrow a column for the font: nothing fits.
    try testing.expectEqual(@as(u32, 0), base(gb).TextFit(rp, text, text.len, &room, null, graphics.TEXT_FORWARD, 100, 7));

    // The glyphs told: the ideograph upright, its origin 7 rows down and
    // 4 left; 'a' and 'b' turned right, their baseline 2 left.
    var glyphs: [4]graphics.TextGlyph = undefined;
    try testing.expectEqual(@as(u32, 3), base(gb).TextGlyphs(rp, text, text.len, &glyphs, glyphs.len));
    try testing.expectEqual(graphics.TextGlyph{ .font = &line, .which = 0x6F22, .flags = 0, .cluster = 0, .x = 7, .y = -4 }, glyphs[0]);
    try testing.expectEqual(graphics.TextGlyph{ .font = &line, .which = 'a', .flags = graphics.GLYPHREQ_TURNED_RIGHT, .cluster = 3, .x = 10, .y = -2 }, glyphs[1]);
    try testing.expectEqual(graphics.TextGlyph{ .font = &line, .which = 'b', .flags = graphics.GLYPHREQ_TURNED_RIGHT, .cluster = 4, .x = 18, .y = -2 }, glyphs[2]);

    // The long vowel mark (Tr) has a form in the font: upright, as glyph
    // 41. The angle bracket (Tr) has none: turned. The comma (Tu) is
    // upright whatever the font has.
    const marks = "\u{30FC}\u{3008}\u{3001}";
    try testing.expectEqual(@as(u32, 3), base(gb).TextGlyphs(rp, marks, marks.len, &glyphs, glyphs.len));
    try testing.expectEqual(graphics.TextGlyph{ .font = &line, .which = 41, .flags = graphics.GLYPHREQ_NUMBER, .cluster = 0, .x = 7, .y = -4 }, glyphs[0]);
    try testing.expectEqual(graphics.TextGlyph{ .font = &line, .which = 0x3008, .flags = graphics.GLYPHREQ_TURNED_RIGHT, .cluster = 3, .x = 10, .y = -2 }, glyphs[1]);
    try testing.expectEqual(graphics.TextGlyph{ .font = &line, .which = 40, .flags = graphics.GLYPHREQ_NUMBER, .cluster = 6, .x = 25, .y = -4 }, glyphs[2]);
    try testing.expectEqual(@as(i32, 28), base(gb).TextLength(rp, marks, marks.len));

    // Bold widens a turned glyph along the column, an upright one across.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FSF_BOLD }, .{} });
    try testing.expectEqual(@as(i32, 28), base(gb).TextLength(rp, text, text.len));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FS_NORMAL }, .{} });

    // Read from right to left: up the column from the point, its first
    // cluster at the bottom. From (20, 30): 'b' turned, its pixel 26
    // rows up, 'a' 18 up; the ideograph's 7 up, left of the middle
    // line.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_RIGHT_TO_LEFT }, .{} });
    @memset(&pixels, 0);
    base(gb).Move(rp, 20, 30);
    base(gb).Text(rp, text, text.len);
    base(gb).GetRPAttrs(rp, &ask_point);
    try testing.expectEqual(graphics.Point{ .x = 20, .y = 4 }, point);
    try testing.expectEqual(@as(usize, 3), litPixels(&surface, &lit));
    try testing.expectEqual([2]u32{ 19, 4 }, lit[0]);
    try testing.expectEqual([2]u32{ 21, 12 }, lit[1]);
    try testing.expectEqual([2]u32{ 16, 23 }, lit[2]);
    base(gb).TextExtent(rp, text, text.len, &room);
    try testing.expectEqual(graphics.TextExtent{ .width = 26, .height = 8, .extent = .{ .min_x = -4, .min_y = -26, .max_x = 4, .max_y = 0 } }, room);
    try testing.expectEqual(@as(i32, 10), base(gb).TextOffsetToX(rp, text, text.len, 3));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_LEFT_TO_RIGHT }, .{} });

    // Every glyph upright: "ab" shaped down the column as well.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_UPRIGHT }, .{} });
    try testing.expectEqual(@as(i32, 30), base(gb).TextLength(rp, text, text.len));
    // Every glyph turned, the baseline on the point: the ideograph
    // across too.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_SIDEWAYS }, .{} });
    try testing.expectEqual(@as(i32, 24), base(gb).TextLength(rp, text, text.len));
    @memset(&pixels, 0);
    base(gb).Move(rp, 20, 2);
    base(gb).Text(rp, "a", 1);
    try testing.expectEqual(@as(usize, 1), litPixels(&surface, &lit));
    try testing.expectEqual([2]u32{ 23, 2 }, lit[0]);
    base(gb).TextExtent(rp, "a", 1, &room);
    try testing.expectEqual(graphics.TextExtent{ .width = 8, .height = 8, .extent = .{ .min_x = -2, .min_y = 0, .max_x = 6, .max_y = 8 } }, room);
    // Turned the other way and read up: the ascent to the left.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_SIDEWAYS_LEFT }, .{} });
    @memset(&pixels, 0);
    base(gb).Move(rp, 20, 30);
    base(gb).Text(rp, "a", 1);
    base(gb).GetRPAttrs(rp, &ask_point);
    try testing.expectEqual(graphics.Point{ .x = 20, .y = 22 }, point);
    try testing.expectEqual(@as(usize, 1), litPixels(&surface, &lit));
    try testing.expectEqual([2]u32{ 16, 29 }, lit[0]);
    base(gb).TextExtent(rp, "a", 1, &room);
    try testing.expectEqual(graphics.TextExtent{ .width = 8, .height = 8, .extent = .{ .min_x = -6, .min_y = -8, .max_x = 2, .max_y = 0 } }, room);
    try testing.expectEqual(@as(u32, 1), base(gb).TextGlyphs(rp, "a", 1, &glyphs, glyphs.len));
    try testing.expectEqual(graphics.TextGlyph{ .font = &line, .which = 'a', .flags = graphics.GLYPHREQ_TURNED_LEFT, .cluster = 0, .x = 0, .y = 0 }, glyphs[0]);

    // A line is kept for each way: across and in a column the same text
    // is asked of the hook once each.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_HORIZONTAL }, .{} });
    shaper.calls = 0;
    try testing.expectEqual(@as(i32, 16), base(gb).TextLength(rp, "ba", 2));
    try testing.expectEqual(@as(i32, 16), base(gb).TextLength(rp, "ba", 2));
    try testing.expectEqual(@as(u32, 1), shaper.calls);
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_UPRIGHT }, .{} });
    try testing.expectEqual(@as(i32, 20), base(gb).TextLength(rp, "ba", 2));
    try testing.expectEqual(@as(i32, 20), base(gb).TextLength(rp, "ba", 2));
    try testing.expectEqual(@as(u32, 2), shaper.calls);

    base(gb).FreeRastPort(rp);
    try testing.expect(base(gb).AttemptRemFont(&line));
    try tearDown(gb);
}

test "revision 65: a column in a font that does not shape one - a cell for each cluster, as tall as the font, its advance centred" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const rp = base(gb).CreateRastPortTagList(&.{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_UPRIGHT },
        .{},
    }) orelse return error.NoRastPort;
    var point: graphics.Point = .{};
    const ask_point = [_]TagItem{ .{ .tag = graphics.RPTAG_Cursor, .data = @intFromPtr(&point) }, .{} };
    var lit: [16][2]u32 = undefined;

    // A font of bitmaps alone: 'a' and 'b' each in a cell of 8 rows, the
    // middle of its 8 columns on the middle line, its baseline 6 rows
    // below the cell's top.
    var plain = fonts.TextFont{ .node = .{ .name = "list.font" }, .image = @ptrCast(&list_font) };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&plain) }, .{} });
    try testing.expectEqual(@as(i32, 16), base(gb).TextLength(rp, "ab", 2));
    base(gb).Move(rp, 20, 2);
    base(gb).Text(rp, "ab", 2);
    base(gb).GetRPAttrs(rp, &ask_point);
    try testing.expectEqual(graphics.Point{ .x = 20, .y = 18 }, point);
    // Each a bar of 8 columns: on row 2 of the first cell, row 4 of the
    // second.
    try testing.expectEqual(@as(usize, 16), litPixels(&surface, &lit));
    try testing.expectEqual([2]u32{ 16, 4 }, lit[0]);
    try testing.expectEqual([2]u32{ 16, 14 }, lit[8]);
    try testing.expect(pixelAt(&surface, 23, 4) != 0 and pixelAt(&surface, 24, 4) == 0 and pixelAt(&surface, 23, 14) != 0);
    var glyphs: [4]graphics.TextGlyph = undefined;
    try testing.expectEqual(@as(u32, 2), base(gb).TextGlyphs(rp, "ab", 2, &glyphs, glyphs.len));
    try testing.expectEqual(graphics.TextGlyph{ .font = &plain, .which = 'b', .flags = 0, .cluster = 1, .x = 14, .y = -4 }, glyphs[1]);

    // A hook that cannot shape a column: cells as well, and the line not
    // kept - asked again the next time.
    var shaper = ColumnShaper{ .no_columns = true };
    var shape_hook = sdk.utility.Hook{ .entry = &ColumnShaper.shape, .data = &shaper };
    var make_hook = sdk.utility.Hook{ .entry = &ColumnShaper.make, .data = &shaper };
    var line = fonts.TextFont{ .node = .{ .name = "column.font" }, .image = @ptrCast(&column_font), .render = &make_hook, .shape = &shape_hook };
    try testing.expect(base(gb).AddFont(&line));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) }, .{} });
    try testing.expectEqual(@as(i32, 16), base(gb).TextLength(rp, "ab", 2));
    try testing.expectEqual(@as(i32, 16), base(gb).TextLength(rp, "ab", 2));
    try testing.expectEqual(@as(u32, 2), shaper.calls);
    // In a mixed column only the ideograph stands in its cell; "ab" is
    // shaped across.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_MIXED }, .{} });
    try testing.expectEqual(@as(i32, 24), base(gb).TextLength(rp, "\u{6F22}ab", 5));

    // The paper under JAM2: the line's rows turned, along the text. A
    // sideways 'a' from (20, 2): the bar down column 23, rows 2 to 9, on
    // a ground from column 18 to 25.
    base(gb).SetRPAttrs(rp, &.{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&plain) },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_SIDEWAYS },
        .{ .tag = graphics.RPTAG_BPen, .data = graphics.penRGB(0, 0, 255) },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM2 },
        .{},
    });
    @memset(&pixels, 0);
    base(gb).Move(rp, 20, 2);
    base(gb).Text(rp, "a", 1);
    try testing.expectEqual(@as(usize, 64), litPixels(&surface, &lit));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 23, 2));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 23, 9));
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 18, 2));
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 25, 9));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 }, .{} });

    // A font of palette entries turned: its red, then the pen, down the
    // column. One of 32-bit colour upright in its cell: red whole at the
    // cell's left.
    var colour = fonts.TextFont{ .node = .{ .name = "colour.font" }, .image = @ptrCast(&colour_font) };
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&colour) }, .{} });
    @memset(&pixels, 0);
    base(gb).Move(rp, 20, 2);
    base(gb).Text(rp, "c", 1);
    try testing.expectEqual(@as(usize, 2), litPixels(&surface, &lit));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 21, 2));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 21, 3));
    var rgba = fonts.TextFont{ .node = .{ .name = "rgba.font" }, .image = @ptrCast(&rgba_font) };
    base(gb).SetRPAttrs(rp, &.{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&rgba) },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_UPRIGHT },
        .{},
    });
    @memset(&pixels, 0);
    base(gb).Move(rp, 20, 2);
    base(gb).Text(rp, "r", 1);
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 18, 3));
    try testing.expect(pixelAt(&surface, 19, 3) != 0 and pixelAt(&surface, 20, 3) != 0 and pixelAt(&surface, 21, 3) == 0);
    try testing.expectEqual(@as(usize, 3), litPixels(&surface, &lit));

    base(gb).FreeRastPort(rp);
    try testing.expect(base(gb).AttemptRemFont(&line));
    try tearDown(gb);
}

test "a font's shape hook: a text laid out is kept with the font, until a hand makes room" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 32 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 32, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var shaper = Shaper{};
    var missing = Missing{};
    var shape_hook = sdk.utility.Hook{ .entry = &Shaper.shape, .data = &shaper };
    var make_hook = sdk.utility.Hook{ .entry = &Missing.make, .data = &missing };
    var tall = fonts.TextFont{ .node = .{ .name = "tall.font" }, .image = @ptrCast(&tall_font) };
    var line = fonts.TextFont{ .node = .{ .name = "shaped.font" }, .image = @ptrCast(&shape_font), .fallback = &tall, .render = &make_hook, .shape = &shape_hook };
    try testing.expect(base(gb).AddFont(&line));
    const store = kept_glyphs.storeOf(&line) orelse return error.NoStore;
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) }, .{} });

    // Shaped once: measured, drawn and placed again from what was kept.
    try testing.expectEqual(@as(i32, 14), base(gb).TextLength(rp, "AV", 2));
    try testing.expectEqual(@as(u32, 1), shaper.calls);
    try testing.expectEqual(@as(u32, 1), kept_lines.countOf(store));
    try testing.expectEqual(@as(i32, 14), base(gb).TextLength(rp, "AV", 2));
    base(gb).Move(rp, 2, 10);
    base(gb).Text(rp, "AV", 2);
    try testing.expectEqual(@as(u32, 2), litCount(&surface));
    try testing.expect(pixelAt(&surface, 2, 6) != 0 and pixelAt(&surface, 8, 6) != 0);
    try testing.expectEqual(@as(i32, 6), base(gb).TextOffsetToX(rp, "AV", 2, 1));
    try testing.expectEqual(@as(u32, 1), shaper.calls);
    // A style is drawn over the line kept, not kept apart.
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FSF_BOLD }, .{} });
    try testing.expectEqual(@as(i32, 16), base(gb).TextLength(rp, "AV", 2));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_TextStyle, .data = graphics.FS_NORMAL }, .{} });
    try testing.expectEqual(@as(u32, 1), shaper.calls);
    // Another text, if only a piece of this one, is shaped for itself.
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "A", 1));
    try testing.expectEqual(@as(u32, 2), shaper.calls);
    try testing.expectEqual(@as(u32, 2), kept_lines.countOf(store));

    // A glyph that could not be made this time: the text is laid out
    // without the font's hook, and not kept. The next call has the
    // glyph, shapes the text and keeps it.
    try testing.expectEqual(@as(i32, 5), base(gb).TextLength(rp, "\u{0915}", 3));
    try testing.expectEqual(@as(u32, 0), missing.left);
    try testing.expectEqual(@as(u32, 2), shaper.calls);
    try testing.expectEqual(@as(u32, 2), kept_lines.countOf(store));
    try testing.expectEqual(@as(i32, 5), base(gb).TextLength(rp, "\u{0915}", 3));
    try testing.expectEqual(@as(u32, 3), shaper.calls);
    try testing.expectEqual(@as(i32, 5), base(gb).TextLength(rp, "\u{0915}", 3));
    try testing.expectEqual(@as(u32, 3), shaper.calls);
    try testing.expectEqual(@as(u32, 3), kept_lines.countOf(store));

    // Room for more: a line used since the hand last passed it is
    // passed over once, and the first one that was not goes. "AV" was
    // used, "A" was not.
    const letters = "Veif";
    var text: [4]u8 = undefined;
    var made: u32 = 0;
    var number: u32 = 0;
    while (kept_lines.countOf(store) < kept_lines.slot_count) : (number += 1) {
        var left = number;
        for (&text) |*byte| {
            byte.* = letters[left % letters.len];
            left /= letters.len;
        }
        _ = base(gb).TextLength(rp, &text, text.len);
        made += 1;
    }
    try testing.expectEqual(kept_lines.slot_count - 3, made);
    _ = base(gb).TextLength(rp, "AAA", 3);
    try testing.expectEqual(kept_lines.slot_count, kept_lines.countOf(store));
    const calls = shaper.calls;
    try testing.expectEqual(@as(i32, 14), base(gb).TextLength(rp, "AV", 2));
    try testing.expectEqual(calls, shaper.calls);
    try testing.expectEqual(@as(i32, 8), base(gb).TextLength(rp, "A", 1));
    try testing.expectEqual(calls + 1, shaper.calls);

    // Taken off the list, the font gives its lines back with its glyphs.
    try testing.expect(base(gb).RemFont(&line));
    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

/// 8 rows, baseline 6, ink: the text forms of the presentation test,
/// one pixel on row 2 each - '1', the watch (U+231A) and the heart
/// (U+2764); '?' is the default.
const text_form_spec = fontimage.Spec{
    .height = 8,
    .baseline = 6,
    .x_size = 8,
    .default_char = '?',
    .glyphs = &.{
        testGlyph('1', 8, 0, 2, 1, 1, &.{0x80}),
        testGlyph('?', 8, 0, 0, 8, 1, &.{0xFF}),
        testGlyph(0x231A, 8, 0, 2, 1, 1, &.{0x80}),
        testGlyph(0x2764, 8, 0, 2, 1, 1, &.{0x80}),
    },
};
const text_form_font: [fontimage.imageSize(text_form_spec)]u8 align(4) = fontimage.build(text_form_spec);

/// The same in 32-bit colour, one red pixel on row 2 each, and the face
/// (U+1F600) the other font lacks; '1' is the default.
const picture_form_spec = fontimage.Spec{
    .height = 8,
    .baseline = 6,
    .x_size = 8,
    .kind = .rgba32,
    .default_char = '1',
    .glyphs = &.{
        testGlyph('1', 8, 0, 2, 1, 1, &.{ 0xFF, 0, 0, 0xFF }),
        testGlyph(0x231A, 8, 0, 2, 1, 1, &.{ 0xFF, 0, 0, 0xFF }),
        testGlyph(0x2764, 8, 0, 2, 1, 1, &.{ 0xFF, 0, 0, 0xFF }),
        testGlyph(0x1F600, 8, 0, 2, 1, 1, &.{ 0xFF, 0, 0, 0xFF }),
    },
};
const picture_form_font: [fontimage.imageSize(picture_form_spec)]u8 align(4) = fontimage.build(picture_form_spec);

/// The two hooks of the presentation test's fonts. The shaper: a
/// selector (U+FE0E, U+FE0F) is no glyph; a font of colour draws a
/// keycap - '1', U+FE0F, U+20E3 - as its glyph 40; a character the
/// font's image holds is its glyph, eight columns on; any other is
/// glyph 0. The maker has glyph 40, a red pixel on row 2.
const Presenter = struct {
    fn shape(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        _ = hook;
        const font: *const fonts.TextFont = @ptrCast(@alignCast(object.?));
        const request: *graphics.ShapeRequest = @ptrCast(@alignCast(message.?));
        const text = request.text[0..request.length];
        var made: u32 = 0;
        var at: usize = 0;
        while (at < text.len) {
            const here: u32 = @intCast(at);
            const code = sdk.utility.utf8.next(text, &at);
            if (code == 0xFE0E or code == 0xFE0F) continue;
            const keycap = "\xEF\xB8\x8F\xE2\x83\xA3";
            if (code == '1' and font.image.kind == .rgba32 and std.mem.startsWith(u8, text[at..], keycap)) {
                at += keycap.len;
                Shaper.put(request, &made, .{ .which = 40, .flags = graphics.GLYPHREQ_NUMBER, .cluster = here, .advance = 8 });
            } else if (fontimage.find(font.image, code) != null) {
                Shaper.put(request, &made, .{ .which = code, .cluster = here, .advance = 8 });
            } else {
                Shaper.put(request, &made, .{ .which = 0, .flags = graphics.GLYPHREQ_NUMBER, .cluster = here, .advance = 8 });
            }
        }
        request.count = made;
        return if (made > request.room) graphics.SHAPE_ROOM else graphics.SHAPE_OK;
    }

    fn make(hook: *sdk.utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
        _ = hook;
        _ = object;
        const request: *graphics.GlyphRequest = @ptrCast(@alignCast(message.?));
        if (request.flags & graphics.GLYPHREQ_NUMBER == 0 or request.which != 40) return graphics.GLYPH_NONE;
        request.kind = .rgba32;
        request.size = 4;
        if (request.room < 4) return graphics.GLYPH_ROOM;
        @memcpy(request.pixels[0..4], &[_]u8{ 0xFF, 0, 0, 0xFF });
        request.glyph = .{ .width = 1, .rows = 1, .top = 2, .advance = 8, .pitch = 4 };
        return graphics.GLYPH_OK;
    }
};

test "revision 44: an emoji is drawn by the font that has the form it asks for, a picture or text" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [64 * 8 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 64, .height = 8, .pitch = 128, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(255, 255, 255) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var shape_hook = sdk.utility.Hook{ .entry = &Presenter.shape };
    var make_hook = sdk.utility.Hook{ .entry = &Presenter.make };
    const pen: u16 = 0xFFFF;
    const red: u16 = 0xF800;
    const heart = "\xE2\x9D\xA4";
    const watch = "\xE2\x8C\x9A";
    const face = "\xF0\x9F\x98\x80";
    const as_text = "\xEF\xB8\x8E";
    const as_picture = "\xEF\xB8\x8F";
    const Case = struct { text: []const u8, first: u16, width: i32 = 8 };
    const draw = struct {
        fn all(g: *GraphicsBase, port: *graphics.RastPort, to: *rtg.Surface, bytes: []u8, cases: []const Case) !void {
            for (cases) |case| {
                @memset(bytes, 0);
                base(g).Move(port, 0, 6);
                base(g).Text(port, case.text.ptr, @intCast(case.text.len));
                try testing.expectEqual(case.first, pixelAt(to, 0, 2));
                try testing.expectEqual(case.width, base(g).TextLength(port, case.text.ptr, @intCast(case.text.len)));
            }
        }
    };

    // A text font with a colour font behind it.
    var picture = fonts.TextFont{ .node = .{ .name = "picture.font" }, .image = @ptrCast(&picture_form_font), .render = &make_hook, .shape = &shape_hook };
    var line = fonts.TextFont{ .node = .{ .name = "text.font" }, .image = @ptrCast(&text_form_font), .fallback = &picture, .shape = &shape_hook };
    try testing.expect(base(gb).AddFont(&picture));
    try testing.expect(base(gb).AddFont(&line));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&line) }, .{} });
    try draw.all(gb, rp, &surface, &pixels, &.{
        // Text by default, and a picture when asked for.
        .{ .text = heart, .first = pen },
        .{ .text = heart ++ as_picture, .first = red },
        .{ .text = heart ++ as_text, .first = pen },
        // A picture by default, though the text font has it, and text
        // when asked for.
        .{ .text = watch, .first = red },
        .{ .text = watch ++ as_picture, .first = red },
        .{ .text = watch ++ as_text, .first = pen },
        // A digit is a digit, and with the keycap's two marks the one
        // glyph the colour font makes of the three.
        .{ .text = "1", .first = pen },
        .{ .text = "1" ++ as_picture ++ "\xE2\x83\xA3", .first = red },
        // What only one font has is that font's.
        .{ .text = face, .first = red },
        .{ .text = "1" ++ face, .first = pen, .width = 16 },
    });
    // Two clusters of the one character, each in its font.
    @memset(&pixels, 0);
    base(gb).Move(rp, 0, 6);
    base(gb).Text(rp, heart ++ heart ++ as_picture, 9);
    try testing.expectEqual(pen, pixelAt(&surface, 0, 2));
    try testing.expectEqual(red, pixelAt(&surface, 8, 2));
    try testing.expectEqual(@as(u32, 2), litCount(&surface));
    try testing.expect(base(gb).RemFont(&line));
    try testing.expect(base(gb).RemFont(&picture));

    // The other way round: the form decides, not the order.
    var behind = fonts.TextFont{ .node = .{ .name = "text.font" }, .image = @ptrCast(&text_form_font), .shape = &shape_hook };
    var front = fonts.TextFont{ .node = .{ .name = "picture.font" }, .image = @ptrCast(&picture_form_font), .fallback = &behind, .render = &make_hook, .shape = &shape_hook };
    try testing.expect(base(gb).AddFont(&behind));
    try testing.expect(base(gb).AddFont(&front));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&front) }, .{} });
    try draw.all(gb, rp, &surface, &pixels, &.{
        .{ .text = heart, .first = pen },
        .{ .text = heart ++ as_picture, .first = red },
        .{ .text = watch, .first = red },
        .{ .text = watch ++ as_text, .first = pen },
        // No emoji: the chain's order.
        .{ .text = "1", .first = red },
    });
    try testing.expect(base(gb).RemFont(&front));
    try testing.expect(base(gb).RemFont(&behind));

    // A form no font of the chain has: the font that has the cluster.
    var alone = fonts.TextFont{ .node = .{ .name = "text.font" }, .image = @ptrCast(&text_form_font), .shape = &shape_hook };
    try testing.expect(base(gb).AddFont(&alone));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&alone) }, .{} });
    try draw.all(gb, rp, &surface, &pixels, &.{
        .{ .text = heart ++ as_picture, .first = pen },
        .{ .text = watch, .first = pen },
    });
    try testing.expect(base(gb).RemFont(&alone));
    var only = fonts.TextFont{ .node = .{ .name = "picture.font" }, .image = @ptrCast(&picture_form_font), .render = &make_hook, .shape = &shape_hook };
    try testing.expect(base(gb).AddFont(&only));
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&only) }, .{} });
    try draw.all(gb, rp, &surface, &pixels, &.{
        .{ .text = heart, .first = red },
        .{ .text = heart ++ as_text, .first = red },
    });
    try testing.expect(base(gb).RemFont(&only));

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

/// A font for the matching test: `listSpec` at `rows`, drawn in `style`,
/// with `flags` in its image.
fn matchSpec(rows: u16, style: graphics.FontStyle, flags: graphics.FontFlags) fontimage.Spec {
    var spec = listSpec(style);
    spec.height = rows;
    spec.flags = flags;
    return spec;
}
const match_8: [fontimage.imageSize(matchSpec(8, 0, graphics.FPF_DESIGNED))]u8 align(4) =
    fontimage.build(matchSpec(8, 0, graphics.FPF_DESIGNED));
const match_8_italic: [fontimage.imageSize(matchSpec(8, graphics.FSF_ITALIC, graphics.FPF_DESIGNED))]u8 align(4) =
    fontimage.build(matchSpec(8, graphics.FSF_ITALIC, graphics.FPF_DESIGNED));
const match_10_scaled: [fontimage.imageSize(matchSpec(10, 0, 0))]u8 align(4) =
    fontimage.build(matchSpec(10, 0, 0));

test "OpenFont: the nearest font of the name, by height, style and flags" {
    const gb = try setUp();
    defer kexec.deinit();

    var list = [_]fonts.TextFont{
        .{ .node = .{ .name = "match.font" }, .image = @ptrCast(&match_8) },
        .{ .node = .{ .name = "match.font" }, .image = @ptrCast(&match_8_italic) },
        .{ .node = .{ .name = "match.font" }, .image = @ptrCast(&match_10_scaled) },
    };
    for (&list) |*font| try testing.expect(base(gb).AddFont(font));

    // Exact.
    const plain = base(gb).OpenFont(&.{ .name = "match.font", .y_size = 8 }).?;
    try testing.expectEqual(&list[0], plain);
    // Italic asked for: the font drawn italic, not the plain one leaned.
    const leaning = base(gb).OpenFont(&.{ .name = "match.font", .y_size = 8, .style = graphics.FSF_ITALIC }).?;
    try testing.expectEqual(&list[1], leaning);
    // Bold asked for: none is drawn bold, and the plain one costs least,
    // since a style drawn and not asked for costs more than one missing.
    const heavy = base(gb).OpenFont(&.{ .name = "match.font", .y_size = 8, .style = graphics.FSF_BOLD }).?;
    try testing.expectEqual(&list[0], heavy);
    // 10 rows: the scaled one, unless only a drawn size will do.
    const ten = base(gb).OpenFont(&.{ .name = "match.font", .y_size = 10 }).?;
    try testing.expectEqual(&list[2], ten);
    const drawn = base(gb).OpenFont(&.{ .name = "match.font", .y_size = 10, .flags = graphics.FPF_DESIGNED }).?;
    try testing.expectEqual(&list[0], drawn);

    // Points: at 72 DPI (no board to say otherwise) a point is a row; at
    // 170, 10 points is 24 rows, rounded; OpenFont goes by the rows.
    try testing.expectEqual(@as(u32, 10), base(gb).FontRows(&.{ .name = "", .y_size = 10, .flags = graphics.FPF_POINTS }));
    gb.screen_dpi = 170;
    try testing.expectEqual(@as(u32, 24), base(gb).FontRows(&.{ .name = "", .y_size = 10, .flags = graphics.FPF_POINTS }));
    try testing.expectEqual(@as(u32, 10), base(gb).FontRows(&.{ .name = "", .y_size = 10 }));
    try testing.expectEqual(@as(u32, 7), base(gb).FontRows(&.{ .name = "", .y_size = 3, .flags = graphics.FPF_POINTS }));
    gb.screen_dpi = 144;
    const by_points = base(gb).OpenFont(&.{ .name = "match.font", .y_size = 5, .flags = graphics.FPF_POINTS }).?;
    try testing.expectEqual(&list[2], by_points);
    base(gb).CloseFont(by_points);
    gb.screen_dpi = 72;

    // The weights themselves.
    const want = graphics.TextAttr{ .name = "", .y_size = 11 };
    const shorter = graphics.TextAttr{ .name = "", .y_size = 8, .flags = graphics.FPF_DISKFONT };
    const taller = graphics.TextAttr{ .name = "", .y_size = 12 };
    try testing.expectEqual(graphics.MAXFONTMATCHWEIGHT - 3 * 32, base(gb).WeighTAMatch(&want, &shorter, null));
    try testing.expectEqual(graphics.MAXFONTMATCHWEIGHT - 128, base(gb).WeighTAMatch(&want, &taller, null));
    try testing.expectEqual(graphics.MAXFONTMATCHWEIGHT, base(gb).WeighTAMatch(&want, &want, null));
    const designed = graphics.TextAttr{ .name = "", .y_size = 11, .flags = graphics.FPF_DESIGNED };
    try testing.expectEqual(@as(i32, 0), base(gb).WeighTAMatch(&designed, &taller, null));
    try testing.expect(base(gb).WeighTAMatch(&designed, &shorter, null) > 0);

    // AskFont describes what OpenFont would find again.
    var pixels: [8 * 8 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 8, .height = 8, .pitch = 16, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var asked: graphics.TextAttr = undefined;
    base(gb).AskFont(rp, &asked);
    try testing.expectEqual(@as(u16, 0), asked.y_size);
    base(gb).SetRPAttrs(rp, &.{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(leaning) }, .{} });
    base(gb).AskFont(rp, &asked);
    try testing.expectEqualStrings("match.font", std.mem.span(asked.name));
    try testing.expectEqual(@as(u16, 8), asked.y_size);
    try testing.expectEqual(graphics.FSF_ITALIC, asked.style);
    const again = base(gb).OpenFont(&asked).?;
    try testing.expectEqual(leaning, again);
    base(gb).FreeRastPort(rp);

    // The walk sees the ROM's two and the test's three, in list order.
    base(gb).LockFonts();
    var seen: u32 = 0;
    var walked = base(gb).NextFont(null);
    while (walked) |font| : (walked = base(gb).NextFont(font)) seen += 1;
    base(gb).UnlockFonts();
    try testing.expectEqual(@as(u32, 5), seen);
    // Never waiting: refused while open, like RemFont.
    try testing.expect(!base(gb).AttemptRemFont(&list[1]));

    // Open, so RemFont refuses; closed, it takes it off; off already, it
    // says the same, since nobody holds it.
    try testing.expect(!base(gb).RemFont(&list[1]));
    for ([_]*graphics.TextFont{ plain, leaning, heavy, ten, drawn, again }) |font| base(gb).CloseFont(font);
    for (&list) |*font| try testing.expect(base(gb).RemFont(font));
    try testing.expect(base(gb).RemFont(&list[0]));
    try testing.expect(base(gb).OpenFont(&.{ .name = "match.font", .y_size = 8 }) == null);
    try tearDown(gb);
}

test "revision 59: a font's tags weighed against a request's, and answered by AskFont" {
    const gb = try setUp();
    defer kexec.deinit();

    // Three of one name and height: a face described by a tag, the same
    // at an em too, and the font that is no more than its name.
    const weight_tag = sdk.utility.TAG_USER + 1;
    const em_tag = sdk.utility.TAG_USER + 2;
    const light_tags = [_]TagItem{ .{ .tag = weight_tag, .data = 300 }, .{} };
    const em_tags = [_]TagItem{ .{ .tag = weight_tag, .data = 300 }, .{ .tag = em_tag, .data = 1024 }, .{} };
    var list = [_]fonts.TextFont{
        .{ .node = .{ .name = "faces.font" }, .image = @ptrCast(&match_8), .tags = &light_tags },
        .{ .node = .{ .name = "faces.font" }, .image = @ptrCast(&match_8), .tags = &em_tags },
        .{ .node = .{ .name = "faces.font" }, .image = @ptrCast(&match_8) },
    };
    for (&list) |*font| try testing.expect(base(gb).AddFont(font));

    // Without tags the font without them, though the faces came first;
    // with them the face they describe.
    const plain = base(gb).OpenFont(&.{ .name = "faces.font", .y_size = 8 }).?;
    try testing.expectEqual(&list[2], plain);
    const light = base(gb).OpenFont(&.{ .name = "faces.font", .y_size = 8, .tags = &light_tags }).?;
    try testing.expectEqual(&list[0], light);
    // Alike in what they say, in another list.
    const asked_em = [_]TagItem{ .{ .tag = em_tag, .data = 1024 }, .{ .tag = weight_tag, .data = 300 }, .{} };
    const at_em = base(gb).OpenFont(&.{ .name = "faces.font", .y_size = 8, .tags = &asked_em }).?;
    try testing.expectEqual(&list[1], at_em);

    // The weights: a tag on one side only, or with other data, costs
    // 1024; the lists are walked as utility.library walks them.
    const want = graphics.TextAttr{ .name = "", .y_size = 8, .tags = &light_tags };
    const bare = graphics.TextAttr{ .name = "", .y_size = 8 };
    const heavier = [_]TagItem{ .{ .tag = weight_tag, .data = 400 }, .{} };
    try testing.expectEqual(graphics.MAXFONTMATCHWEIGHT, base(gb).WeighTAMatch(&want, &bare, &light_tags));
    try testing.expectEqual(graphics.MAXFONTMATCHWEIGHT - 1024, base(gb).WeighTAMatch(&want, &bare, null));
    try testing.expectEqual(graphics.MAXFONTMATCHWEIGHT - 1024, base(gb).WeighTAMatch(&want, &bare, &heavier));
    try testing.expectEqual(graphics.MAXFONTMATCHWEIGHT - 1024, base(gb).WeighTAMatch(&want, &bare, &em_tags));
    try testing.expectEqual(graphics.MAXFONTMATCHWEIGHT - 2048, base(gb).WeighTAMatch(&bare, &bare, &em_tags));
    // The target's own `tags` are not read: only `target_tags` are.
    try testing.expectEqual(graphics.MAXFONTMATCHWEIGHT, base(gb).WeighTAMatch(&bare, &want, null));
    const rest = [_]TagItem{ .{ .tag = em_tag, .data = 1024 }, .{} };
    const chained = [_]TagItem{
        .{ .tag = sdk.utility.TAG_IGNORE, .data = 7 },
        .{ .tag = weight_tag, .data = 300 },
        .{ .tag = sdk.utility.TAG_MORE, .data = @intFromPtr(&rest) },
    };
    const followed = graphics.TextAttr{ .name = "", .y_size = 8, .tags = &chained };
    try testing.expectEqual(graphics.MAXFONTMATCHWEIGHT, base(gb).WeighTAMatch(&followed, &bare, &em_tags));
    // Rows still count, and a tag counts for more than a few of them.
    const taller = graphics.TextAttr{ .name = "", .y_size = 9, .tags = &light_tags };
    try testing.expectEqual(graphics.MAXFONTMATCHWEIGHT - 32 - 1024, base(gb).WeighTAMatch(&taller, &bare, &em_tags));

    // AskFont answers the tags, and they open the font again.
    var pixels: [8 * 8 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 8, .height = 8, .pitch = 16, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(at_em) },
        .{},
    };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var asked: graphics.TextAttr = undefined;
    base(gb).AskFont(rp, &asked);
    try testing.expectEqual(@as(?[*]const TagItem, &em_tags), asked.tags);
    const again = base(gb).OpenFont(&asked).?;
    try testing.expectEqual(at_em, again);
    base(gb).FreeRastPort(rp);

    for ([_]*graphics.TextFont{ plain, light, at_em, again }) |font| base(gb).CloseFont(font);
    for (&list) |*font| try testing.expect(base(gb).RemFont(font));
    try tearDown(gb);
}

test "the font list: added, found, and refused while it is open" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [32 * 16 * 2]u8 = @splat(0);
    var surface = rtg.Surface{ .pixels = &pixels, .width = 32, .height = 16, .pitch = 64, .size_bytes = pixels.len, .format = .rgb565 };
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;

    // A font of the test's own.
    var mine = fonts.TextFont{ .node = .{ .name = "test.font" }, .image = @ptrCast(&list_font) };

    // Not on the list, so not found.
    try testing.expect(base(gb).OpenFont(&.{ .name = "test.font", .y_size = 8 }) == null);
    try testing.expect(base(gb).AddFont(@ptrCast(&mine)));
    // Twice is refused rather than putting it on twice.
    try testing.expect(!base(gb).AddFont(@ptrCast(&mine)));

    const found = base(gb).OpenFont(&.{ .name = "test.font", .y_size = 8 }) orelse return error.NoFont;
    try testing.expectEqual(@as(*graphics.TextFont, @ptrCast(&mine)), found);
    // Open, so it cannot be taken away from under whoever has it.
    try testing.expect(!base(gb).RemFont(found));
    base(gb).CloseFont(found);
    try testing.expect(base(gb).RemFont(@ptrCast(&mine)));
    try testing.expect(base(gb).OpenFont(&.{ .name = "test.font", .y_size = 8 }) == null);
    // The ROM's two are untouched by all of that.
    try testing.expect(base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 16 }) != null);

    // What a font is, and which styles are left to ask for.
    var what: graphics.FontExtent = .{};
    const sixteen = base(gb).OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 16 }).?;
    base(gb).FontExtent(sixteen, &what);
    try testing.expectEqual(@as(i32, 8), what.width);
    try testing.expectEqual(@as(i32, 16), what.height);
    try testing.expectEqual(@as(i32, 13), what.baseline);
    try testing.expectEqual(graphics.FS_NORMAL, what.style);
    try testing.expectEqual(what.height, what.extent.max_y - what.extent.min_y);
    base(gb).CloseFont(sixteen);
    base(gb).CloseFont(sixteen);

    // A font drawn extended: extending it again is not on offer.
    mine.image = @ptrCast(&list_font_extended);
    base(gb).FontExtent(@ptrCast(&mine), &what);
    try testing.expectEqual(graphics.FSF_EXTENDED, what.style);
    const use_mine = [_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(&mine) }, .{} };
    base(gb).SetRPAttrs(rp, &use_mine);
    const offered = base(gb).AskSoftStyle(rp);
    try testing.expectEqual(@as(u32, 0), offered & graphics.FSF_EXTENDED);
    try testing.expect(offered & graphics.FSF_BOLD != 0);

    // Asking for extended on a font that already is changes nothing, and
    // does not widen it twice.
    const before = base(gb).TextLength(rp, "ab", 2);
    try testing.expectEqual(@as(u32, 0), base(gb).SetSoftStyle(rp, graphics.FSF_EXTENDED, 0xFF));
    try testing.expectEqual(before, base(gb).TextLength(rp, "ab", 2));
    // And enable keeps out what the caller will not allow.
    try testing.expectEqual(graphics.FSF_BOLD, base(gb).SetSoftStyle(rp, graphics.FSF_BOLD | graphics.FSF_ITALIC, graphics.FSF_BOLD));

    base(gb).FreeRastPort(rp);
    try tearDown(gb);
}

/// A pixel of a `bgra32` surface as the pen it stands for: the bytes lie
/// B, G, R, A, so read as a little-endian word they are 0xAARRGGBB.
fn pen32At(surface: *const rtg.Surface, x: u32, y: u32) u32 {
    const at = surface.pixels.? + @as(usize, y) * surface.pitch + x * 4;
    return @as(u32, at[0]) | @as(u32, at[1]) << 8 | @as(u32, at[2]) << 16 | @as(u32, at[3]) << 24;
}

test "BlendPixelArray: laid over what is there, by each pixel's own coverage" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 4]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 8,
        .height = 4,
        .pitch = 32,
        .size_bytes = pixels.len,
        .format = .bgra32,
    };
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    const rgba32 = @intFromEnum(rtg.bitmaps.PixelFormat.rgba32);

    // Black to lay over, so the mixing is the coverage itself.
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 0, 0) }, .{} });
    base(gb).RectFill(@ptrCast(rp), &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });

    // Four white pixels: covered fully, not at all, half, and a quarter.
    const white = [_]u8{
        0xFF, 0xFF, 0xFF, 0xFF,
        0xFF, 0xFF, 0xFF, 0x00,
        0xFF, 0xFF, 0xFF, 0x80,
        0xFF, 0xFF, 0xFF, 0x40,
    };
    base(gb).BlendPixelArray(@ptrCast(rp), &white, 16, rgba32, 0, 0, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 1 });
    try testing.expectEqual(graphics.penRGB(0xFF, 0xFF, 0xFF), pen32At(&surface, 0, 0));
    try testing.expectEqual(graphics.penRGB(0, 0, 0), pen32At(&surface, 1, 0));
    try testing.expectEqual(graphics.penRGB(0x80, 0x80, 0x80), pen32At(&surface, 2, 0));
    try testing.expectEqual(graphics.penRGB(0x40, 0x40, 0x40), pen32At(&surface, 3, 0));

    // What it writes is opaque: the surface keeps no coverage of its own,
    // so blending the same picture again mixes with what came of the
    // first time rather than with the black.
    base(gb).BlendPixelArray(@ptrCast(rp), &white, 16, rgba32, 0, 0, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 1 });
    try testing.expectEqual(graphics.penRGB(0xC0, 0xC0, 0xC0), pen32At(&surface, 2, 0));

    // A format with no colours is refused, and nothing is written.
    var err: i32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&err) }, .{} };
    base(gb).BlendPixelArray(@ptrCast(rp), &white, 16, @intFromEnum(rtg.bitmaps.PixelFormat.indexed8), 0, 0, &.{ .min_x = 4, .min_y = 0, .max_x = 8, .max_y = 1 });
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, err);
    try testing.expectEqual(graphics.penRGB(0, 0, 0), pen32At(&surface, 4, 0));

    base(gb).FreeRastPort(@ptrCast(rp));
}

test "ScalePixelArray: every pixel the nearest one of the picture, clipped the same either way" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 8 * 4]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 8,
        .height = 8,
        .pitch = 32,
        .size_bytes = pixels.len,
        .format = .bgra32,
    };
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    const rgba32 = @intFromEnum(rtg.bitmaps.PixelFormat.rgba32);

    // Two by two: red, green over blue, white.
    const four = [_]u8{
        0xFF, 0, 0,    0xFF, 0,    0xFF, 0,    0xFF,
        0,    0, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
    };
    const whole = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 2 };

    // Twice the size: each pixel becomes two by two.
    base(gb).ScalePixelArray(@ptrCast(rp), &four, 8, rgba32, &whole, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 4 });
    try testing.expectEqual(graphics.penRGB(0xFF, 0, 0), pen32At(&surface, 0, 0));
    try testing.expectEqual(graphics.penRGB(0xFF, 0, 0), pen32At(&surface, 1, 1));
    try testing.expectEqual(graphics.penRGB(0, 0xFF, 0), pen32At(&surface, 2, 0));
    try testing.expectEqual(graphics.penRGB(0, 0, 0xFF), pen32At(&surface, 0, 2));
    try testing.expectEqual(graphics.penRGB(0xFF, 0xFF, 0xFF), pen32At(&surface, 3, 3));

    // Down to one pixel: the first of the four, since each destination
    // pixel is the nearest of the source and nothing is mixed.
    @memset(&pixels, 0);
    base(gb).ScalePixelArray(@ptrCast(rp), &four, 8, rgba32, &whole, &.{ .min_x = 0, .min_y = 0, .max_x = 1, .max_y = 1 });
    try testing.expectEqual(graphics.penRGB(0xFF, 0, 0), pen32At(&surface, 0, 0));

    // Clipped: the piece that is drawn holds the pixels it would have
    // held had the whole of it been drawn.
    @memset(&pixels, 0);
    const clip = graphics.Rect{ .min_x = 2, .min_y = 0, .max_x = 8, .max_y = 8 };
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} });
    base(gb).ScalePixelArray(@ptrCast(rp), &four, 8, rgba32, &whole, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 4 });
    // Nothing was written left of the clip: the pixels are as the test
    // cleared them, which is no colour and no coverage at all.
    try testing.expectEqual(@as(u32, 0), pen32At(&surface, 1, 0));
    try testing.expectEqual(graphics.penRGB(0, 0xFF, 0), pen32At(&surface, 2, 0));
    try testing.expectEqual(graphics.penRGB(0xFF, 0xFF, 0xFF), pen32At(&surface, 3, 3));

    // An empty source or destination writes nothing and is no error.
    var err: i32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&err) }, .{} };
    base(gb).ScalePixelArray(@ptrCast(rp), &four, 8, rgba32, &whole, &.{ .min_x = 4, .min_y = 4, .max_x = 4, .max_y = 8 });
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_OK, err);
    try testing.expectEqual(@as(u32, 0), pen32At(&surface, 4, 4));

    base(gb).FreeRastPort(@ptrCast(rp));
}

/// A YUV picture of four by two for the tests: a luma ramp, one chroma
/// pair to the left half and another to the right, laid out as NV12 and
/// as I420.
const Look = struct {
    matrix: u8 = rtg.RTGYUV_BT709,
    range: u8 = rtg.RTGYUV_LIMITED,
};

const TestYuv = struct {
    const luma = [_]u8{ 16, 60, 120, 235, 40, 80, 160, 200 };
    const pairs = [_]u8{ 90, 200, 180, 70 };
    const blue = [_]u8{ 90, 180 };
    const red = [_]u8{ 200, 70 };

    fn nv12(look: Look) rtg.RtgYuv {
        return .{ .y = &luma, .cb = &pairs, .y_pitch = 4, .c_pitch = 4, .layout = rtg.RTGYUV_NV12, .matrix = look.matrix, .range = look.range };
    }

    fn planar(look: Look) rtg.RtgYuv {
        return .{ .y = &luma, .cb = &blue, .cr = &red, .y_pitch = 4, .c_pitch = 2, .layout = rtg.RTGYUV_I420, .matrix = look.matrix, .range = look.range };
    }

    /// The colour of pixel (x, y), as the converter works it out.
    fn pen(look: Look, x: usize, y: usize) graphics.Pen {
        const c = yuv.colorsFor(look.matrix, look.range, 8, null).?;
        return yuv.penFor(c, luma[y * 4 + x], blue[x / 2], red[x / 2]);
    }
};

const yuv = @import("blit/_yuv.zig");

test "WriteYUVPixelArray: a frame put down as colours, NV12 and I420 alike, clipped and cut" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 4 * 4]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 8,
        .height = 4,
        .pitch = 32,
        .size_bytes = pixels.len,
        .format = .bgra32,
    };
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var err: i32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&err) }, .{} };
    const colors = Look{};

    // The whole picture at (1, 1): each pixel its own Y and the chroma of
    // the two by two it is in.
    const nv12 = TestYuv.nv12(colors);
    base(gb).WriteYUVPixelArray(@ptrCast(rp), &nv12, 0, 0, &.{ .min_x = 1, .min_y = 1, .max_x = 5, .max_y = 3 });
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_OK, err);
    for (0..2) |y| for (0..4) |x| {
        try testing.expectEqual(TestYuv.pen(colors, x, y), pen32At(&surface, @intCast(1 + x), @intCast(1 + y)));
    };
    try testing.expectEqual(@as(u32, 0), pen32At(&surface, 0, 1));
    try testing.expectEqual(@as(u32, 0), pen32At(&surface, 5, 1));

    // The same picture in two chroma planes is the same picture.
    @memset(&pixels, 0);
    const planar = TestYuv.planar(colors);
    base(gb).WriteYUVPixelArray(@ptrCast(rp), &planar, 0, 0, &.{ .min_x = 1, .min_y = 1, .max_x = 5, .max_y = 3 });
    for (0..2) |y| for (0..4) |x| {
        try testing.expectEqual(TestYuv.pen(colors, x, y), pen32At(&surface, @intCast(1 + x), @intCast(1 + y)));
    };

    // From an odd column: pixel 1 takes the left chroma, 2 the right.
    @memset(&pixels, 0);
    base(gb).WriteYUVPixelArray(@ptrCast(rp), &nv12, 1, 1, &.{ .min_x = 0, .min_y = 0, .max_x = 3, .max_y = 1 });
    for (0..3) |x| try testing.expectEqual(TestYuv.pen(colors, 1 + x, 1), pen32At(&surface, @intCast(x), 0));

    // Clipped at the front: cut, not slid.
    @memset(&pixels, 0);
    const clip = graphics.Rect{ .min_x = 3, .min_y = 0, .max_x = 8, .max_y = 4 };
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} });
    base(gb).WriteYUVPixelArray(@ptrCast(rp), &nv12, 0, 0, &.{ .min_x = 1, .min_y = 1, .max_x = 5, .max_y = 3 });
    try testing.expectEqual(@as(u32, 0), pen32At(&surface, 2, 1));
    try testing.expectEqual(TestYuv.pen(colors, 2, 0), pen32At(&surface, 3, 1));
    try testing.expectEqual(TestYuv.pen(colors, 3, 1), pen32At(&surface, 4, 2));

    // A layout, colours or planes it does not know: refused, nothing
    // written.
    @memset(&pixels, 0);
    var bad = nv12;
    bad.layout = 7;
    base(gb).WriteYUVPixelArray(@ptrCast(rp), &bad, 0, 0, &.{ .min_x = 4, .min_y = 0, .max_x = 8, .max_y = 2 });
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, err);
    bad = planar;
    bad.cr = null;
    base(gb).WriteYUVPixelArray(@ptrCast(rp), &bad, 0, 0, &.{ .min_x = 4, .min_y = 0, .max_x = 8, .max_y = 2 });
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, err);
    bad = nv12;
    bad.matrix = 5;
    base(gb).WriteYUVPixelArray(@ptrCast(rp), &bad, 0, 0, &.{ .min_x = 4, .min_y = 0, .max_x = 8, .max_y = 2 });
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, err);
    for (0..8) |x| try testing.expectEqual(@as(u32, 0), pen32At(&surface, @intCast(x), 0));

    base(gb).FreeRastPort(@ptrCast(rp));
}

test "WriteYUVPixelArray: into the surface's own format, whatever it is" {
    const gb = try setUp();
    defer kexec.deinit();

    const colors = Look{ .matrix = rtg.RTGYUV_BT601, .range = rtg.RTGYUV_FULL };
    const nv12 = TestYuv.nv12(colors);
    for ([_]rtg.bitmaps.PixelFormat{ .rgba32, .rgb24, .bgr24, .rgb565, .argb1555, .gray8 }) |format| {
        var pixels: [4 * 2 * 4 + 1]u8 = @splat(0);
        const bytes = rastport.formatBits(format) / 8;
        // One byte in, so a four-byte format's rows are not aligned for a
        // word: the pixels go down a byte at a time instead.
        var surface = rtg.Surface{
            .pixels = pixels[1..].ptr,
            .width = 4,
            .height = 2,
            .pitch = 4 * bytes,
            .size_bytes = pixels.len - 1,
            .format = format,
        };
        const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} };
        const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
        base(gb).WriteYUVPixelArray(@ptrCast(rp), &nv12, 0, 0, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 2 });
        for (0..2) |y| for (0..4) |x| {
            const at = surface.pixels.? + y * surface.pitch + x * bytes;
            const want = rastport.packPen(format, TestYuv.pen(colors, x, y)).?;
            try testing.expectEqual(want, loadPixel(at, bytes));
        };
        base(gb).FreeRastPort(@ptrCast(rp));
    }
}

fn loadPixel(at: [*]const u8, bytes: u32) u32 {
    var value: u32 = 0;
    for (0..bytes) |i| value |= @as(u32, at[i]) << @intCast(i * 8);
    return value;
}

test "ScaleYUVPixelArray: the nearest pixel, clipped the same either way; smooth keeps a flat picture flat" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [8 * 8 * 4]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 8,
        .height = 8,
        .pitch = 32,
        .size_bytes = pixels.len,
        .format = .bgra32,
    };
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    const colors = Look{};
    const nv12 = TestYuv.nv12(colors);
    const whole = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 2 };

    // Twice the size: each pixel becomes two by two.
    base(gb).ScaleYUVPixelArray(@ptrCast(rp), &nv12, &whole, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });
    for (0..4) |y| for (0..8) |x| {
        try testing.expectEqual(TestYuv.pen(colors, x / 2, y / 2), pen32At(&surface, @intCast(x), @intCast(y)));
    };

    // Three wide from four: pixel k takes k * 4 / 3.
    @memset(&pixels, 0);
    base(gb).ScaleYUVPixelArray(@ptrCast(rp), &nv12, &whole, &.{ .min_x = 0, .min_y = 0, .max_x = 3, .max_y = 1 });
    for (0..3) |x| try testing.expectEqual(TestYuv.pen(colors, x * 4 / 3, 0), pen32At(&surface, @intCast(x), 0));

    // Clipped: the piece drawn holds what it would have held whole.
    @memset(&pixels, 0);
    const clip = graphics.Rect{ .min_x = 3, .min_y = 1, .max_x = 8, .max_y = 8 };
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} });
    base(gb).ScaleYUVPixelArray(@ptrCast(rp), &nv12, &whole, &.{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 4 });
    try testing.expectEqual(@as(u32, 0), pen32At(&surface, 2, 1));
    try testing.expectEqual(@as(u32, 0), pen32At(&surface, 3, 0));
    for (1..4) |y| for (3..8) |x| {
        try testing.expectEqual(TestYuv.pen(colors, x / 2, y / 2), pen32At(&surface, @intCast(x), @intCast(y)));
    };
    const all = graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 8, .max_y = 8 };
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&all) }, .{} });

    // Smooth, a picture of one colour made larger and smaller is that
    // colour everywhere.
    const flat_luma = [_]u8{150} ** 16;
    const flat_pairs = [_]u8{ 100, 170 } ** 4;
    const flat = rtg.RtgYuv{ .y = &flat_luma, .cb = &flat_pairs, .y_pitch = 4, .c_pitch = 4, .matrix = colors.matrix, .range = colors.range };
    const flat_pen = yuv.penFor(yuv.colorsFor(colors.matrix, colors.range, 8, null).?, 150, 100, 170);
    base(gb).SetRPAttrs(@ptrCast(rp), &[_]TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = 1 }, .{} });
    for ([_]i32{ 2, 3, 7, 8 }) |size| {
        @memset(&pixels, 0);
        base(gb).ScaleYUVPixelArray(@ptrCast(rp), &flat, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 4 }, &.{ .min_x = 0, .min_y = 0, .max_x = size, .max_y = size });
        for (0..@intCast(size)) |y| for (0..@intCast(size)) |x| {
            try testing.expectEqual(flat_pen, pen32At(&surface, @intCast(x), @intCast(y)));
        };
    }

    // Smooth and halved: each pixel the mean of the two by two it covers.
    // Stripes of black and white luma make grey; the chroma is flat.
    const stripes_luma = [_]u8{ 16, 235, 16, 235 } ** 4;
    const stripes = rtg.RtgYuv{ .y = &stripes_luma, .cb = &flat_pairs, .y_pitch = 4, .c_pitch = 4, .matrix = colors.matrix, .range = colors.range };
    @memset(&pixels, 0);
    base(gb).ScaleYUVPixelArray(@ptrCast(rp), &stripes, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 4 }, &.{ .min_x = 0, .min_y = 0, .max_x = 2, .max_y = 2 });
    const grey = yuv.penFor(yuv.colorsFor(colors.matrix, colors.range, 8, null).?, (16 + 235 + 1) / 2, 100, 170);
    for (0..2) |y| for (0..2) |x| try testing.expectEqual(grey, pen32At(&surface, @intCast(x), @intCast(y)));

    // An empty source or destination writes nothing and is no error.
    var err: i32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&err) }, .{} };
    @memset(&pixels, 0);
    base(gb).ScaleYUVPixelArray(@ptrCast(rp), &nv12, &whole, &.{ .min_x = 4, .min_y = 4, .max_x = 4, .max_y = 8 });
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_OK, err);
    try testing.expectEqual(@as(u32, 0), pen32At(&surface, 4, 4));

    base(gb).FreeRastPort(@ptrCast(rp));
}

test "WritePixelArray: a picture put down as it is, converted, clipped and cut; WriteLUTPixelArray through a table" {
    const gb = try setUp();
    defer kexec.deinit();

    var pixels: [16 * 8 * 2]u8 = @splat(0);
    var surface = rtg.Surface{
        .pixels = &pixels,
        .width = 16,
        .height = 8,
        .pitch = 32,
        .size_bytes = pixels.len,
        .format = .rgb565,
    };
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{} };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var err: i32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&err) }, .{} };

    // In the surface's own format: the rows as they are, from (1, 0) of a
    // picture three wide.
    const same = [_]u16{ 0x1111, 0x2222, 0x3333, 0x4444, 0x5555, 0x6666 };
    base(gb).WritePixelArray(@ptrCast(rp), @ptrCast(&same), 6, @intFromEnum(rtg.bitmaps.PixelFormat.rgb565), 1, 0, &.{ .min_x = 4, .min_y = 2, .max_x = 6, .max_y = 4 });
    try testing.expectEqual(@as(u16, 0x2222), pixelAt(&surface, 4, 2));
    try testing.expectEqual(@as(u16, 0x3333), pixelAt(&surface, 5, 2));
    try testing.expectEqual(@as(u16, 0x5555), pixelAt(&surface, 4, 3));
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 6, 2));

    // From rgba32 - bytes r, g, b, a - converted to each pixel's rgb565.
    const rgba = [_]u8{ 0xFF, 0, 0, 0xFF, 0, 0xFF, 0, 0xFF, 0, 0, 0xFF, 0x00, 0xFF, 0xFF, 0xFF, 0xFF };
    base(gb).WritePixelArray(@ptrCast(rp), &rgba, 16, @intFromEnum(rtg.bitmaps.PixelFormat.rgba32), 0, 0, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 1 });
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0x07E0), pixelAt(&surface, 1, 0));
    // Its alpha is not used: a pixel of no coverage goes down all the same.
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 2, 0));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 3, 0));

    // Clipped at the front: cut, not slid - the picture's second pixel
    // lands on the clip's first column.
    @memset(&pixels, 0);
    const clip = graphics.Rect{ .min_x = 1, .min_y = 0, .max_x = 16, .max_y = 8 };
    const narrow = [_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} };
    base(gb).SetRPAttrs(@ptrCast(rp), &narrow);
    base(gb).WritePixelArray(@ptrCast(rp), &rgba, 16, @intFromEnum(rtg.bitmaps.PixelFormat.rgba32), 0, 0, &.{ .min_x = 0, .min_y = 0, .max_x = 4, .max_y = 1 });
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 0, 0));
    try testing.expectEqual(@as(u16, 0x07E0), pixelAt(&surface, 1, 0));

    // A format with no colours is refused, and nothing is written.
    base(gb).WritePixelArray(@ptrCast(rp), &rgba, 16, @intFromEnum(rtg.bitmaps.PixelFormat.indexed8), 0, 0, &.{ .min_x = 8, .min_y = 0, .max_x = 12, .max_y = 1 });
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, err);
    try testing.expectEqual(@as(u16, 0), pixelAt(&surface, 8, 0));

    // Colour numbers through a table: two rows of four, from the second.
    var table: [256]graphics.Pen = @splat(graphics.penRGB(0, 0, 0));
    table[1] = graphics.penRGB(255, 0, 0);
    table[2] = graphics.penRGB(0, 255, 0);
    table[3] = graphics.penRGB(255, 255, 255);
    const chunky = [_]u8{ 9, 9, 9, 9, 0, 1, 2, 3 };
    base(gb).WriteLUTPixelArray(@ptrCast(rp), &chunky, 4, &table, 0, 1, &.{ .min_x = 4, .min_y = 5, .max_x = 8, .max_y = 6 });
    base(gb).GetRPAttrs(@ptrCast(rp), &ask);
    try testing.expectEqual(graphics.GERR_OK, err);
    try testing.expectEqual(@as(u16, 0x0000), pixelAt(&surface, 4, 5));
    try testing.expectEqual(@as(u16, 0xF800), pixelAt(&surface, 5, 5));
    try testing.expectEqual(@as(u16, 0x07E0), pixelAt(&surface, 6, 5));
    try testing.expectEqual(@as(u16, 0xFFFF), pixelAt(&surface, 7, 5));
    // A new table, the same numbers: the palette changed.
    table[1] = graphics.penRGB(0, 0, 255);
    base(gb).WriteLUTPixelArray(@ptrCast(rp), &chunky, 4, &table, 0, 1, &.{ .min_x = 4, .min_y = 5, .max_x = 8, .max_y = 6 });
    try testing.expectEqual(@as(u16, 0x001F), pixelAt(&surface, 5, 5));

    base(gb).FreeRastPort(@ptrCast(rp));
    try tearDown(gb);
}

// --- the drawing loops against a pixel at a time ----------------------------
//
// The software paths go by rows, columns and runs, with the pen and the
// mode worked out once (`Brush`, `Stencil`). Here each of them is held to
// what the library wrote when it went a pixel at a time - the mode decided
// and the pixel packed for each, every mix divided by 255 - in every format
// a RastPort can have, every draw mode, a translucent pen and an opaque
// one, rows aligned and not, and through two clip targets that put the
// pieces of one drawing at two different offsets.

/// The pixels a call is expected to write, worked out a pixel at a time.
const Reference = struct {
    surface: *rtg.Surface,
    targets: *const [2]graphics.ClipTarget,
    mode: u32,
    fg: graphics.Pen,
    bg: graphics.Pen,

    /// The target a point of the RastPort lands in, if any.
    fn target(r: *const Reference, x: i32, y: i32) ?*const graphics.ClipTarget {
        for (r.targets) |*t| if (t.rect.contains(x, y)) return t;
        return null;
    }

    /// One pixel in a pen, as `plotPen` decided it for each before.
    fn plot(r: *const Reference, x: i32, y: i32, back: bool) void {
        const t = r.target(x, y) orelse return;
        const pen = if (back) r.bg else r.fg;
        const format = r.surface.format;
        const bytes = @max(rastport.formatBits(format) / 8, 1);
        const at = r.surface.pixels.? + @as(usize, @intCast(y + t.dy)) * r.surface.pitch +
            @as(usize, @intCast(x + t.dx)) * bytes;
        var value: u32 = 0;
        for (0..bytes) |i| value |= @as(u32, at[i]) << @intCast(i * 8);
        const packed_pen = rastport.packPen(format, pen).?;
        const out = if (r.mode & graphics.DRMD_COMPLEMENT != 0)
            value ^ (if (bytes >= 4) 0xFFFF_FFFF else (@as(u32, 1) << @intCast(bytes * 8)) - 1)
        else if (r.mode & graphics.DRMD_BLEND != 0 and !graphics.penIsOpaque(pen))
            rastport.packPen(format, slowOver(pen, rastport.unpackPen(format, value))) orelse packed_pen
        else
            packed_pen;
        for (0..bytes) |i| at[i] = @truncate(out >> @intCast(i * 8));
    }

    /// The pen a fill takes.
    fn fill(r: *const Reference, x: i32, y: i32) void {
        r.plot(x, y, r.mode & graphics.DRMD_INVERSVID != 0);
    }

    /// One pixel of a solid line: the pattern's ink, every bit set.
    fn ink(r: *const Reference, x: i32, y: i32) void {
        if (r.mode & graphics.DRMD_INVERSVID == 0) return r.plot(x, y, false);
        if (r.mode & graphics.DRMD_JAM2 != 0) r.plot(x, y, true);
    }

    /// One pixel of a shape, as `stencil` put it down.
    fn stencil(r: *const Reference, x: i32, y: i32, set: bool) void {
        const lit = if (r.mode & graphics.DRMD_INVERSVID != 0) !set else set;
        if (lit) {
            r.plot(x, y, false);
        } else if (r.mode & graphics.DRMD_JAM2 != 0) {
            r.plot(x, y, true);
        }
    }

    /// A line as Bresenham's walk took it a point at a time, clipped to
    /// each target as `Draw` clips it.
    fn line(r: *const Reference, x0: i32, y0: i32, x1: i32, y1: i32) void {
        for (r.targets) |*t| {
            const seg = drawing.clipSegment(t.rect, x0, y0, x1, y1) orelse continue;
            var x = seg[0];
            var y = seg[1];
            const dx: i32 = @intCast(@abs(seg[2] - seg[0]));
            const dy: i32 = @intCast(@abs(seg[3] - seg[1]));
            var err = dx - dy;
            while (true) {
                r.ink(x, y);
                if (x == seg[2] and y == seg[3]) break;
                const e2 = err * 2;
                if (e2 > -dy) {
                    err -= dy;
                    x += if (seg[2] > seg[0]) 1 else -1;
                }
                if (e2 < dx) {
                    err += dx;
                    y += if (seg[3] > seg[1]) 1 else -1;
                }
            }
        }
    }
};

/// `src` over `dst` with each channel divided by 255, as it was.
fn slowOver(src: graphics.Pen, dst: graphics.Pen) graphics.Pen {
    const a: u32 = src >> 24;
    if (a == 0xFF) return src;
    if (a == 0) return dst;
    var mixed: graphics.Pen = 0xFF00_0000;
    var shift: u5 = 0;
    while (shift < 24) : (shift += 8) {
        mixed |= (((src >> shift & 0xFF) * a + (dst >> shift & 0xFF) * (255 - a) + 127) / 255) << shift;
    }
    return mixed;
}

test "the drawing loops write what a pixel at a time wrote, in every format and mode" {
    const gb = try setUp();
    defer kexec.deinit();
    const g = base(gb);

    const formats = [_]rtg.bitmaps.PixelFormat{ .rgb565, .bgra32, .rgba32, .bgr24, .rgb24, .argb1555, .gray8 };
    const modes = [_]u32{
        graphics.DRMD_JAM1,
        graphics.DRMD_JAM2,
        graphics.DRMD_JAM1 | graphics.DRMD_COMPLEMENT,
        graphics.DRMD_JAM1 | graphics.DRMD_BLEND,
        graphics.DRMD_JAM2 | graphics.DRMD_BLEND,
        graphics.DRMD_JAM2 | graphics.DRMD_INVERSVID,
        graphics.DRMD_JAM1 | graphics.DRMD_INVERSVID | graphics.DRMD_BLEND,
    };
    const pens = [_][2]graphics.Pen{
        .{ graphics.penARGB(0x80, 200, 40, 90), graphics.penARGB(0xC0, 10, 220, 130) },
        .{ graphics.penRGB(200, 40, 90), graphics.penRGB(10, 220, 130) },
        // No alpha at all, laid over, leaves what is there; one step more
        // is the least a pen can show.
        .{ graphics.penARGB(0, 200, 40, 90), graphics.penARGB(1, 10, 220, 130) },
    };
    const width = 48;
    const height = 24;
    var got_memory: [width * height * 4 + 8]u8 align(8) = undefined;
    var want_memory: [width * height * 4 + 8]u8 align(8) = undefined;
    var prng = std.Random.DefaultPrng.init(0x5eed);
    const random = prng.random();

    // A shape with rows not a whole number of bytes, read from its fourth
    // bit; a tile 16 by 4; a picture of every coverage.
    var shape: [5 * 20]u8 = undefined;
    random.bytes(&shape);
    var tile: [2 * 4]u8 = undefined;
    random.bytes(&tile);
    var picture: [30 * 20 * 4]u8 = undefined;
    random.bytes(&picture);
    for (0..30 * 20) |i| picture[i * 4 + 3] = switch (i % 5) {
        0 => 0,
        1 => 255,
        else => picture[i * 4 + 3],
    };

    for (formats) |format| {
        const bytes = @max(rastport.formatBits(format) / 8, 1);
        for ([_]usize{ 0, 1, 2 }) |offset| {
            var got = sizedSurface(got_memory[offset..][0 .. width * height * bytes], format, width, height);
            var want = sizedSurface(want_memory[offset..][0 .. width * height * bytes], format, width, height);
            // Two pieces of one RastPort, 40 by 20, at two offsets.
            const right_of = graphics.ClipTarget{ .rect = .{ .min_x = 22, .min_y = 0, .max_x = 40, .max_y = 20 }, .surface = &got, .dx = 7, .dy = 3 };
            var got_targets = [2]graphics.ClipTarget{
                .{ .rect = .{ .min_x = 0, .min_y = 0, .max_x = 22, .max_y = 20 }, .surface = &got, .dx = 3, .dy = 1 },
                right_of,
            };
            got_targets[0].next = &got_targets[1];
            var want_targets = got_targets;
            want_targets[0].surface = &want;
            want_targets[1].surface = &want;
            const window = graphics.Rect{ .max_x = 40, .max_y = 20 };

            for (modes) |mode| for (pens) |pen| {
                const tags = [_]TagItem{
                    .{ .tag = graphics.RPTAG_APen, .data = pen[0] },
                    .{ .tag = graphics.RPTAG_BPen, .data = pen[1] },
                    .{ .tag = graphics.RPTAG_DrMd, .data = mode },
                    .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&window) },
                    .{ .tag = graphics.RPTAG_ClipTargets, .data = @intFromPtr(&got_targets[0]) },
                    .{},
                };
                const rp = try onMemory(gb, &got, &tags);
                defer g.FreeRastPort(@ptrCast(rp));
                const ref = Reference{ .surface = &want, .targets = &want_targets, .mode = mode, .fg = pen[0], .bg = pen[1] };

                for (0..9) |case| {
                    random.bytes(got_memory[0..]);
                    @memcpy(&want_memory, &got_memory);
                    switch (case) {
                        0 => {
                            const area = graphics.Rect{ .min_x = 3, .min_y = 2, .max_x = 37, .max_y = 19 };
                            g.RectFill(@ptrCast(rp), &area);
                            var y = area.min_y;
                            while (y < area.max_y) : (y += 1) {
                                var x = area.min_x;
                                while (x < area.max_x) : (x += 1) ref.fill(x, y);
                            }
                        },
                        1 => {
                            g.DrawHLine(@ptrCast(rp), 1, 7, 38);
                            for (1..39) |x| ref.ink(@intCast(x), 7);
                        },
                        2 => {
                            g.DrawVLine(@ptrCast(rp), 21, 1, 18);
                            g.DrawVLine(@ptrCast(rp), 30, 0, 20);
                            for (1..19) |y| ref.ink(21, @intCast(y));
                            for (0..20) |y| ref.ink(30, @intCast(y));
                        },
                        3 => {
                            // Every way a line can go: shallow, steep,
                            // across both pieces, straight back.
                            const ends = [_][4]i32{
                                .{ 0, 0, 39, 19 },  .{ 39, 2, 1, 17 },  .{ 5, 19, 12, 0 },
                                .{ 33, 1, 30, 18 }, .{ 2, 10, 38, 10 }, .{ 37, 12, 4, 12 },
                                .{ 25, 18, 25, 3 }, .{ 18, 5, 26, 9 },
                            };
                            for (ends) |e| {
                                g.Move(@ptrCast(rp), e[0], e[1]);
                                g.Draw(@ptrCast(rp), e[2], e[3]);
                                ref.line(e[0], e[1], e[2], e[3]);
                            }
                        },
                        4 => {
                            const area = graphics.Rect{ .min_x = 2, .min_y = 1, .max_x = 39, .max_y = 18 };
                            g.BltTemplate(@ptrCast(rp), &shape, 5, 3, 1, &area);
                            var y = area.min_y;
                            while (y < area.max_y) : (y += 1) {
                                var x = area.min_x;
                                while (x < area.max_x) : (x += 1) {
                                    ref.stencil(x, y, bitOf(&shape, 5, 3 + x - area.min_x, 1 + y - area.min_y));
                                }
                            }
                        },
                        5 => {
                            const area = graphics.Rect{ .min_x = 1, .min_y = 2, .max_x = 38, .max_y = 19 };
                            g.BltPattern(@ptrCast(rp), &tile, 2, 16, 4, &area);
                            var y = area.min_y;
                            while (y < area.max_y) : (y += 1) {
                                var x = area.min_x;
                                while (x < area.max_x) : (x += 1) {
                                    const t = ref.target(x, y) orelse continue;
                                    ref.stencil(x, y, bitOf(&tile, 2, @mod(x + t.dx, 16), @mod(y + t.dy, 4)));
                                }
                            }
                        },
                        6 => {
                            const area = graphics.Rect{ .min_x = 6, .min_y = 0, .max_x = 34, .max_y = 18 };
                            g.BlendPixelArray(@ptrCast(rp), &picture, 30 * 4, @intFromEnum(rtg.bitmaps.PixelFormat.rgba32), 1, 1, &area);
                            var y = area.min_y;
                            while (y < area.max_y) : (y += 1) {
                                var x = area.min_x;
                                while (x < area.max_x) : (x += 1) {
                                    const t = ref.target(x, y) orelse continue;
                                    const i: usize = @intCast((1 + y - area.min_y) * 30 + 1 + x - area.min_x);
                                    const c = picture[i * 4 ..][0..4];
                                    const colour = graphics.penARGB(c[3], c[0], c[1], c[2]);
                                    const at = want.pixels.? + @as(usize, @intCast(y + t.dy)) * want.pitch + @as(usize, @intCast(x + t.dx)) * bytes;
                                    var value: u32 = 0;
                                    for (0..bytes) |k| value |= @as(u32, at[k]) << @intCast(k * 8);
                                    if (c[3] == 0) continue;
                                    const out = rastport.packPen(format, slowOver(colour, rastport.unpackPen(format, value))).?;
                                    for (0..bytes) |k| at[k] = @truncate(out >> @intCast(k * 8));
                                }
                            }
                        },
                        7 => {
                            // A shape with a hole, and one crossing it.
                            const corners = [_][2]i32{ .{ 2, 1 }, .{ 37, 3 }, .{ 30, 18 }, .{ 4, 15 } };
                            const hole = [_][2]i32{ .{ 12, 6 }, .{ 24, 5 }, .{ 20, 12 } };
                            const across = [_][2]i32{ .{ 0, 9 }, .{ 39, 8 }, .{ 39, 11 }, .{ 0, 12 } };
                            const shapes = [_][]const [2]i32{ &corners, &hole, &across };
                            try testing.expect(g.InitArea(@ptrCast(rp), 32));
                            for (shapes) |s| {
                                try testing.expect(g.AreaMove(@ptrCast(rp), s[0][0], s[0][1]));
                                for (s[1..]) |p| try testing.expect(g.AreaDraw(@ptrCast(rp), p[0], p[1]));
                            }
                            try testing.expect(g.AreaEnd(@ptrCast(rp)));
                            evenOdd(&ref, &shapes);
                        },
                        8 => {
                            // Runs of one pixel, and of a few from an odd
                            // column: all ends, no middle.
                            const thin = [_]graphics.Rect{
                                .{ .min_x = 5, .min_y = 1, .max_x = 6, .max_y = 19 },
                                .{ .min_x = 23, .min_y = 3, .max_x = 26, .max_y = 9 },
                                .{ .min_x = 9, .min_y = 11, .max_x = 16, .max_y = 12 },
                            };
                            for (thin) |area| {
                                g.RectFill(@ptrCast(rp), &area);
                                var y = area.min_y;
                                while (y < area.max_y) : (y += 1) {
                                    var x = area.min_x;
                                    while (x < area.max_x) : (x += 1) ref.fill(x, y);
                                }
                            }
                        },
                        else => unreachable,
                    }
                    if (!std.mem.eql(u8, &got_memory, &want_memory)) {
                        std.debug.print("format {s}, offset {d}, mode {x}, pens {x}, case {d}\n", .{ @tagName(format), offset, mode, pen[0], case });
                        return error.TestUnexpectedResult;
                    }
                }
            };
        }
    }
    try tearDown(gb);
}

/// One bit of a shape, the leftmost in the top bit of the first byte.
fn bitOf(bits: []const u8, pitch: u32, x: i32, y: i32) bool {
    const byte = bits[@as(usize, @intCast(y)) * pitch + @as(usize, @intCast(x)) / 8];
    return byte >> @intCast(7 - @as(u32, @intCast(x)) % 8) & 1 != 0;
}

/// Shapes filled even-odd as AreaEnd filled them before: every edge of
/// every shape looked at for each row.
fn evenOdd(ref: *const Reference, shapes: []const []const [2]i32) void {
    var y: i32 = 0;
    while (y < 20) : (y += 1) {
        var xs: [16]i32 = undefined;
        var found: usize = 0;
        for (shapes) |s| {
            for (s, 0..) |a, i| {
                const b = s[(i + 1) % s.len];
                if (a[1] == b[1]) continue;
                if (y < @min(a[1], b[1]) or y >= @max(a[1], b[1])) continue;
                xs[found] = a[0] + @divTrunc((y - a[1]) * (b[0] - a[0]), b[1] - a[1]);
                found += 1;
            }
        }
        std.mem.sort(i32, xs[0..found], {}, std.sort.asc(i32));
        var pair: usize = 0;
        while (pair + 1 < found) : (pair += 2) {
            var x = xs[pair];
            while (x <= xs[pair + 1]) : (x += 1) {
                if (x >= 0 and x < 40) ref.fill(x, y);
            }
        }
    }
}

// --- a buffer with no drawing state, by the engine or by the cores -----------

const blits = @import("blit/_blit.zig");
const scaling = @import("blit/_scale.zig");

/// A buffer of the test's own that names no board: plain memory, as the
/// three calls take it.
fn plainBitMap(memory: []u8, width: u32, height: u32, format: rtg.bitmaps.PixelFormat) rtg.RtgBitMap {
    const pitch: u32 = @intCast(memory.len / height);
    return .{ .pixels = memory.ptr, .width = width, .height = height, .pitch = pitch, .size_bytes = memory.len, .format = format };
}

fn wordAt(memory: []const u8, pitch: u32, x: usize, y: usize) u32 {
    return std.mem.readInt(u32, memory[y * pitch + x * 4 ..][0..4], .little);
}

test "BltBitMapRects: every rectangle cut to both sides and moved, by the board's engine where it takes them" {
    const gb = try setUp();
    defer kexec.deinit();

    // Plain memory: the cores' job, here the caller's alone.
    var from_memory: [16 * 8 * 4]u8 = undefined;
    var to_memory: [16 * 8 * 4]u8 = undefined;
    var before: [to_memory.len]u8 = undefined;
    var prng = std.Random.DefaultPrng.init(20);
    prng.random().bytes(&from_memory);
    prng.random().bytes(&to_memory);
    before = to_memory;
    const from = plainBitMap(&from_memory, 16, 8, .bgra32);
    var to = plainBitMap(&to_memory, 16, 8, .bgra32);
    const list = [_]rtg.RtgCopy{
        .{ .src_x = 0, .src_y = 0, .width = 4, .height = 3, .dest_x = 1, .dest_y = 1 },
        // Off the right edge and above the top: cut to what is inside.
        .{ .src_x = 2, .src_y = 2, .width = 8, .height = 4, .dest_x = 12, .dest_y = -1 },
        // Nothing of it inside: passed over.
        .{ .src_x = 0, .src_y = 0, .width = 4, .height = 4, .dest_x = 16, .dest_y = 0 },
        .{ .src_x = 0, .src_y = 0, .width = 0, .height = 4, .dest_x = 0, .dest_y = 0 },
    };
    try testing.expectEqual(graphics.GERR_OK, base(gb).BltBitMapRects(@ptrCast(&from), &to, &list, list.len));
    for (0..8) |y| for (0..16) |x| {
        var expected = wordAt(&before, 64, x, y);
        if (x >= 1 and x < 5 and y >= 1 and y < 4) expected = wordAt(&from_memory, 64, x - 1, y - 1);
        if (x >= 12 and y < 3) expected = wordAt(&from_memory, 64, x - 12 + 2, y + 1 + 2);
        try testing.expectEqual(expected, wordAt(&to_memory, 64, x, y));
    };

    // One memory on both sides: a rectangle moved over itself, as
    // BltBitMap moves it.
    before = to_memory;
    const over = [_]rtg.RtgCopy{.{ .src_x = 0, .src_y = 0, .width = 10, .height = 6, .dest_x = 3, .dest_y = 2 }};
    try testing.expectEqual(graphics.GERR_OK, base(gb).BltBitMapRects(@ptrCast(&to), &to, &over, 1));
    for (2..8) |y| for (3..13) |x| try testing.expectEqual(wordAt(&before, 64, x - 3, y - 2), wordAt(&to_memory, 64, x, y));

    // Two formats, or no pixels: an answer and nothing moved.
    var other_memory: [16 * 8 * 2]u8 = @splat(0);
    var other = plainBitMap(&other_memory, 16, 8, .rgb565);
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, base(gb).BltBitMapRects(@ptrCast(&from), &other, &list, 1));
    var none = rtg.RtgBitMap{ .width = 16, .height = 8, .format = .bgra32 };
    try testing.expectEqual(graphics.GERR_BAD_SIZE, base(gb).BltBitMapRects(@ptrCast(&from), &none, &list, 1));

    // A board with an engine: its job, the rectangles together.
    const rb = kernelRtg(gb);
    const rbi: *sdk.interface.rtg.RtgBase = @ptrCast(rb);
    const state = fake.add(rb.sys_base, rbi) orelse return error.NoDriver;
    const board = fake.makeBoard(state) orelse return error.NoBoard;
    const rgb565 = @intFromEnum(rtg.bitmaps.PixelFormat.rgb565);
    const window = rbi.AllocBitMap(board, 8, 4, rgb565, 0) orelse return error.NoBitMap;
    const display = rbi.AllocBitMap(board, 8, 4, rgb565, 0) orelse return error.NoBitMap;
    const row: [*]u16 = @ptrCast(@alignCast(window.pixels.?));
    for (0..8) |x| row[x] = @intCast(0x100 + x);
    const pieces = [_]rtg.RtgCopy{
        .{ .src_x = 0, .src_y = 0, .width = 3, .height = 1, .dest_x = 0, .dest_y = 1 },
        .{ .src_x = 4, .src_y = 0, .width = 2, .height = 1, .dest_x = 5, .dest_y = 2 },
    };
    const jobs = state.log.copy_jobs;
    try testing.expectEqual(graphics.GERR_OK, base(gb).BltBitMapRects(@ptrCast(window), display, &pieces, 2));
    try testing.expectEqual(jobs + 1, state.log.copy_jobs);
    try testing.expectEqual(@as(u32, 2), state.log.last_copy_count);
    const landed: [*]const u16 = @ptrCast(@alignCast(display.pixels.? + 2 * display.pitch));
    try testing.expectEqual(@as(u16, 0x104), landed[5]);

    // The same board with no engine: the same pixels, copied here.
    state.without_engine = true;
    const bare = fake.makeBoard(state) orelse return error.NoBoard;
    const plain = rbi.AllocBitMap(bare, 8, 4, rgb565, 0) orelse return error.NoBitMap;
    try testing.expectEqual(graphics.GERR_OK, base(gb).BltBitMapRects(@ptrCast(window), plain, &pieces, 2));
    try testing.expectEqual(jobs + 1, state.log.copy_jobs);
    const copied: [*]const u16 = @ptrCast(@alignCast(plain.pixels.? + 1 * plain.pitch));
    try testing.expectEqual(@as(u16, 0x102), copied[2]);
    try testing.expectEqual(@as(u16, 0x105), @as([*]const u16, @ptrCast(@alignCast(plain.pixels.? + 2 * plain.pitch)))[6]);

    rbi.FreeBitMap(plain);
    rbi.FreeBitMap(display);
    rbi.FreeBitMap(window);
}

test "BlendBitMapPixels: by each pixel's coverage, at a strength, a picture that covers fully, one row over many" {
    const gb = try setUp();
    defer kexec.deinit();

    var memory: [8 * 4 * 4]u8 = @splat(0);
    var buffer = plainBitMap(&memory, 8, 4, .bgra32);
    const black = graphics.penRGB(0, 0, 0);
    for (0..32) |i| std.mem.writeInt(u32, memory[i * 4 ..][0..4], black, .little);

    // Four white pixels: covered fully, not at all, half, and a quarter.
    const white = [4]u32{ 0xFFFF_FFFF, 0x00FF_FFFF, 0x80FF_FFFF, 0x40FF_FFFF };
    var picture = rtg.RtgPixels{ .pixels = @ptrCast(&white), .pitch = 16, .format = .bgra32 };
    const top = rtg.RtgRect{ .x = 0, .y = 0, .width = 4, .height = 1 };
    try testing.expectEqual(graphics.GERR_OK, base(gb).BlendBitMapPixels(&buffer, &top, &picture, 255));
    try testing.expectEqual(graphics.penRGB(0xFF, 0xFF, 0xFF), wordAt(&memory, 32, 0, 0));
    try testing.expectEqual(black, wordAt(&memory, 32, 1, 0));
    try testing.expectEqual(graphics.penRGB(0x80, 0x80, 0x80), wordAt(&memory, 32, 2, 0));
    try testing.expectEqual(graphics.penRGB(0x40, 0x40, 0x40), wordAt(&memory, 32, 3, 0));

    // At half strength the coverage is taken times 128 / 256.
    const second = rtg.RtgRect{ .x = 0, .y = 1, .width = 4, .height = 1 };
    try testing.expectEqual(graphics.GERR_OK, base(gb).BlendBitMapPixels(&buffer, &second, &picture, 128));
    try testing.expectEqual(graphics.penRGB(0x7F, 0x7F, 0x7F), wordAt(&memory, 32, 0, 1));
    try testing.expectEqual(black, wordAt(&memory, 32, 1, 1));
    try testing.expectEqual(graphics.penRGB(0x40, 0x40, 0x40), wordAt(&memory, 32, 2, 1));

    // A picture that covers fully is laid at the strength alone, whatever
    // its pixels' top byte holds.
    picture.flags = rtg.RTGPIXF_OPAQUE;
    const third = rtg.RtgRect{ .x = 0, .y = 2, .width = 4, .height = 1 };
    try testing.expectEqual(graphics.GERR_OK, base(gb).BlendBitMapPixels(&buffer, &third, &picture, 128));
    for (0..4) |x| try testing.expectEqual(graphics.penRGB(0x80, 0x80, 0x80), wordAt(&memory, 32, x, 2));
    picture.flags = 0;

    // A pitch of 0 lays the one row over every row; a rectangle cut by
    // the buffer's edge takes the picture from where the cut left it.
    for (0..32) |i| std.mem.writeInt(u32, memory[i * 4 ..][0..4], black, .little);
    picture.pitch = 0;
    const tall = rtg.RtgRect{ .x = -2, .y = -1, .width = 4, .height = 9 };
    try testing.expectEqual(graphics.GERR_OK, base(gb).BlendBitMapPixels(&buffer, &tall, &picture, 255));
    for (0..4) |y| {
        try testing.expectEqual(graphics.penRGB(0x80, 0x80, 0x80), wordAt(&memory, 32, 0, y));
        try testing.expectEqual(graphics.penRGB(0x40, 0x40, 0x40), wordAt(&memory, 32, 1, y));
        try testing.expectEqual(black, wordAt(&memory, 32, 2, y));
    }

    // No strength, nothing inside, a corner before the picture, a format
    // with no colours.
    try testing.expectEqual(graphics.GERR_OK, base(gb).BlendBitMapPixels(&buffer, &top, &picture, 0));
    try testing.expectEqual(graphics.GERR_OK, base(gb).BlendBitMapPixels(&buffer, &.{ .x = 8, .y = 0, .width = 4, .height = 1 }, &picture, 255));
    try testing.expectEqual(black, wordAt(&memory, 32, 2, 0));
    picture.x = -1;
    try testing.expectEqual(graphics.GERR_BAD_SIZE, base(gb).BlendBitMapPixels(&buffer, &top, &picture, 255));
    picture.x = 0;
    picture.format = .indexed8;
    try testing.expectEqual(graphics.GERR_BAD_FORMAT, base(gb).BlendBitMapPixels(&buffer, &top, &picture, 255));
    picture.format = .bgra32;

    // A board with an engine is asked, and lays it.
    const rb = kernelRtg(gb);
    const rbi: *sdk.interface.rtg.RtgBase = @ptrCast(rb);
    const state = fake.add(rb.sys_base, rbi) orelse return error.NoDriver;
    const board = fake.makeBoard(state) orelse return error.NoBoard;
    const display = rbi.AllocBitMap(board, 8, 4, @intFromEnum(rtg.bitmaps.PixelFormat.rgb565), 0) orelse return error.NoBitMap;
    picture.pitch = 16;
    const blends = state.log.blends;
    try testing.expectEqual(graphics.GERR_OK, base(gb).BlendBitMapPixels(display, &top, &picture, 255));
    try testing.expectEqual(blends + 1, state.log.blends);
    try testing.expectEqual(@as(u16, 0xFFFF), @as([*]const u16, @ptrCast(@alignCast(display.pixels.?)))[0]);
    rbi.FreeBitMap(display);
}

test "BlendBitMapRect: a colour by its alpha - nothing, a shade, all of it" {
    const gb = try setUp();
    defer kexec.deinit();

    var memory: [8 * 4 * 4]u8 = undefined;
    var buffer = plainBitMap(&memory, 8, 4, .bgra32);
    const grey = graphics.penRGB(0x80, 0x80, 0x80);
    for (0..32) |i| std.mem.writeInt(u32, memory[i * 4 ..][0..4], grey, .little);

    try testing.expectEqual(graphics.GERR_OK, base(gb).BlendBitMapRect(&buffer, &.{ .x = 0, .y = 0, .width = 2, .height = 1 }, 0x00FF_FFFF));
    try testing.expectEqual(grey, wordAt(&memory, 32, 0, 0));
    try testing.expectEqual(graphics.GERR_OK, base(gb).BlendBitMapRect(&buffer, &.{ .x = 2, .y = 0, .width = 2, .height = 1 }, 0x8000_0000));
    try testing.expectEqual(graphics.penRGB(0x40, 0x40, 0x40), wordAt(&memory, 32, 2, 0));
    try testing.expectEqual(graphics.penRGB(0x40, 0x40, 0x40), wordAt(&memory, 32, 3, 0));
    try testing.expectEqual(grey, wordAt(&memory, 32, 4, 0));
    // All of it, and cut to the buffer.
    try testing.expectEqual(graphics.GERR_OK, base(gb).BlendBitMapRect(&buffer, &.{ .x = 6, .y = 3, .width = 9, .height = 9 }, 0xFF10_2030));
    try testing.expectEqual(@as(u32, 0xFF10_2030), wordAt(&memory, 32, 7, 3));
    try testing.expectEqual(grey, wordAt(&memory, 32, 5, 3));
    try testing.expectEqual(grey, wordAt(&memory, 32, 7, 2));

    var none = rtg.RtgBitMap{ .width = 8, .height = 4, .format = .bgra32 };
    try testing.expectEqual(graphics.GERR_BAD_SIZE, base(gb).BlendBitMapRect(&none, &.{ .width = 1, .height = 1 }, 0x8000_0000));

    // A board with an engine is asked, and lays it.
    const rb = kernelRtg(gb);
    const rbi: *sdk.interface.rtg.RtgBase = @ptrCast(rb);
    const state = fake.add(rb.sys_base, rbi) orelse return error.NoDriver;
    const board = fake.makeBoard(state) orelse return error.NoBoard;
    const display = rbi.AllocBitMap(board, 8, 4, @intFromEnum(rtg.bitmaps.PixelFormat.rgb565), 0) orelse return error.NoBitMap;
    const rects = state.log.blend_rects;
    try testing.expectEqual(graphics.GERR_OK, base(gb).BlendBitMapRect(display, &.{ .x = 1, .y = 1, .width = 2, .height = 2 }, 0x80FF_FFFF));
    try testing.expectEqual(rects + 1, state.log.blend_rects);
    try testing.expectEqual(@as(u32, 0x80FF_FFFF), state.log.last_color);
    rbi.FreeBitMap(display);
}

test "a smooth scale on a board's buffer: BitMapScale hands the engine its picture to store, ScalePixelArray its picture to lay" {
    const gb = try setUp();
    defer kexec.deinit();

    const rb = kernelRtg(gb);
    const rbi: *sdk.interface.rtg.RtgBase = @ptrCast(rb);
    const state = fake.add(rb.sys_base, rbi) orelse return error.NoDriver;
    const board = fake.makeBoard(state) orelse return error.NoBoard;
    const display = rbi.AllocBitMap(board, 32, 16, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), 0) orelse return error.NoBitMap;
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(display) }, .{ .tag = graphics.RPTAG_Smooth, .data = 1 }, .{} };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    var picture: [8 * 4]u32 = @splat(0x8040_C020);
    var source = rtg.Surface{ .pixels = @ptrCast(&picture), .width = 8, .height = 4, .pitch = 8 * 4, .size_bytes = @sizeOf(@TypeOf(picture)), .format = .bgra32 };
    const src = graphics.Rect{ .max_x = 8, .max_y = 4 };
    const dest = graphics.Rect{ .max_x = 32, .max_y = 16 };

    // The fake board refuses every scale, and the library draws it: the
    // stored pixel, alpha and all, or the pixel laid by its coverage.
    const scales = state.log.scales;
    base(gb).BitMapScale(&source, &src, rp, &dest);
    try testing.expectEqual(scales + 1, state.log.scales);
    try testing.expectEqual(rtg.RTGPIXF_STORE, state.log.last_pixels.flags);
    try testing.expectEqual(@as(u32, 0x8040_C020), @as([*]const u32, @ptrCast(@alignCast(display.pixels.?)))[0]);
    base(gb).ScalePixelArray(rp, @ptrCast(&picture), 8 * 4, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &src, &dest);
    try testing.expectEqual(scales + 2, state.log.scales);
    try testing.expectEqual(@as(u8, 0), state.log.last_pixels.flags);
    try testing.expectEqual(drawing.over(0x8040_C020, 0x8040_C020), @as([*]const u32, @ptrCast(@alignCast(display.pixels.?)))[0]);

    base(gb).FreeRastPort(rp);
    rbi.FreeBitMap(display);
}

/// A word of 32 bits with its bytes 0 and 2 swapped: `bgra32` as
/// `rgba32`, or back.
fn redBlueSwapped(pen: u32) u32 {
    return pen & 0xFF00_FF00 | (pen >> 16 & 0xFF) | (pen & 0xFF) << 16;
}

test "a smooth scale between bgra32 and rgba32: the sums of two bgra32 surfaces, red and blue where each format keeps them" {
    const gb = try setUp();
    defer kexec.deinit();

    const pitch = 64 * 4;
    var before: [pitch * 40]u8 align(64) = undefined;
    var reference: [before.len]u8 align(64) = undefined;
    var memory: [before.len]u8 align(64) = undefined;
    var picture: [24 * 16]u32 = undefined;
    var prng = std.Random.DefaultPrng.init(37);
    prng.random().bytes(std.mem.sliceAsBytes(&picture));
    // Some pixels that cover fully and some that cover nothing.
    for (0..48) |i| {
        picture[i * 7] |= 0xFF00_0000;
        picture[i * 5 + 3] &= 0x00FF_FFFF;
    }
    var picture_rgba: [picture.len]u32 = undefined;
    for (&picture_rgba, picture) |*to, from| to.* = redBlueSwapped(from);
    const src = graphics.Rect{ .min_x = 2, .min_y = 1, .max_x = 22, .max_y = 15 };
    const Source = struct { pixels: [*]const u8, format: rtg.bitmaps.PixelFormat };
    const sources = [_]Source{ .{ .pixels = @ptrCast(&picture), .format = .bgra32 }, .{ .pixels = @ptrCast(&picture_rgba), .format = .rgba32 } };
    // Made larger, made smaller, and smaller one way alone, each as a
    // piece of the whole.
    const Case = struct { dest: graphics.Rect, piece: graphics.Rect };
    const cases = [_]Case{
        .{ .dest = .{ .min_x = 3, .min_y = 2, .max_x = 60, .max_y = 37 }, .piece = .{ .min_x = 17, .min_y = 9, .max_x = 41, .max_y = 30 } },
        .{ .dest = .{ .min_x = 5, .min_y = 4, .max_x = 14, .max_y = 9 }, .piece = .{ .min_x = 5, .min_y = 4, .max_x = 14, .max_y = 9 } },
        .{ .dest = .{ .min_x = 5, .min_y = 4, .max_x = 50, .max_y = 9 }, .piece = .{ .min_x = 8, .min_y = 5, .max_x = 50, .max_y = 9 } },
    };
    for (cases) |case| {
        for ([_]scaling.Land{ .store, .lay }) |land| {
            prng.random().bytes(&before);
            // Two bgra32 surfaces, which the test above holds to the
            // sampling.
            reference = before;
            var surface = rtg.Surface{ .pixels = &reference, .width = 64, .height = 40, .pitch = pitch, .size_bytes = before.len, .format = .bgra32 };
            const piece = drawing.Piece{ .rect = case.piece, .surface = &surface, .bitmap = null, .dx = 0, .dy = 0 };
            try testing.expect(scaling.smooth(gb, piece, sources[0].pixels, 24 * 4, .bgra32, src, case.dest, land));
            // The rgba32 picture on to bgra32: every byte the same.
            memory = before;
            surface.pixels = &memory;
            try testing.expect(scaling.smooth(gb, piece, sources[1].pixels, 24 * 4, .rgba32, src, case.dest, land));
            try testing.expectEqualSlices(u8, &reference, &memory);
            // Either picture on to rgba32 - what was there in its order
            // too: every word the reference's, red and blue swapped.
            surface.format = .rgba32;
            for (sources) |source| {
                for (0..40) |row| for (0..64) |column| {
                    std.mem.writeInt(u32, memory[row * pitch + column * 4 ..][0..4], redBlueSwapped(wordAt(&before, pitch, column, row)), .little);
                };
                try testing.expect(scaling.smooth(gb, piece, source.pixels, 24 * 4, source.format, src, case.dest, land));
                for (0..40) |row| for (0..64) |column| {
                    try testing.expectEqual(redBlueSwapped(wordAt(&reference, pitch, column, row)), wordAt(&memory, pitch, column, row));
                };
            }
        }
    }

    // Through ScalePixelArray: the rgba32 picture laid into a smooth
    // RastPort of bgra32 as the bgra32 one is.
    var surface = rtg.Surface{ .pixels = &memory, .width = 64, .height = 40, .pitch = pitch, .size_bytes = memory.len, .format = .bgra32 };
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{ .tag = graphics.RPTAG_Smooth, .data = 1 }, .{} };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    defer base(gb).FreeRastPort(rp);
    const dest = cases[0].dest;
    prng.random().bytes(&before);
    memory = before;
    base(gb).ScalePixelArray(rp, sources[0].pixels, 24 * 4, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &src, &dest);
    reference = memory;
    memory = before;
    base(gb).ScalePixelArray(rp, sources[1].pixels, 24 * 4, @intFromEnum(rtg.bitmaps.PixelFormat.rgba32), &src, &dest);
    try testing.expectEqualSlices(u8, &reference, &memory);
}

test "a smooth scale of 32 bits a pixel: each pixel what the sampling answers, made larger and made smaller, a piece as the whole" {
    const gb = try setUp();
    defer kexec.deinit();

    const pitch = 64 * 4;
    var memory: [pitch * 40]u8 align(64) = undefined;
    var before: [memory.len]u8 = undefined;
    var picture: [24 * 16]u32 = undefined;
    var prng = std.Random.DefaultPrng.init(21);
    prng.random().bytes(std.mem.sliceAsBytes(&picture));
    // Some pixels that cover fully and some that cover nothing.
    for (0..48) |i| {
        picture[i * 7] |= 0xFF00_0000;
        picture[i * 5 + 3] &= 0x00FF_FFFF;
    }
    var surface = rtg.Surface{ .pixels = &memory, .width = 64, .height = 40, .pitch = pitch, .size_bytes = memory.len, .format = .bgra32 };
    const pixels: [*]const u8 = @ptrCast(&picture);
    const src = graphics.Rect{ .min_x = 2, .min_y = 1, .max_x = 22, .max_y = 15 };
    const Case = struct { dest: graphics.Rect, piece: graphics.Rect };
    const cases = [_]Case{
        // Larger both ways, whole and a piece of it.
        .{ .dest = .{ .min_x = 3, .min_y = 2, .max_x = 60, .max_y = 37 }, .piece = .{ .min_x = 3, .min_y = 2, .max_x = 60, .max_y = 37 } },
        .{ .dest = .{ .min_x = 3, .min_y = 2, .max_x = 60, .max_y = 37 }, .piece = .{ .min_x = 17, .min_y = 9, .max_x = 41, .max_y = 30 } },
        // Smaller both ways, and smaller one way alone.
        .{ .dest = .{ .min_x = 5, .min_y = 4, .max_x = 14, .max_y = 9 }, .piece = .{ .min_x = 5, .min_y = 4, .max_x = 14, .max_y = 9 } },
        .{ .dest = .{ .min_x = 5, .min_y = 4, .max_x = 50, .max_y = 9 }, .piece = .{ .min_x = 8, .min_y = 5, .max_x = 50, .max_y = 9 } },
    };
    for (cases) |case| {
        for ([_]scaling.Land{ .store, .lay }) |land| {
            prng.random().bytes(&memory);
            before = memory;
            const piece = drawing.Piece{ .rect = case.piece, .surface = &surface, .bitmap = null, .dx = 0, .dy = 0 };
            try testing.expect(scaling.smooth(gb, piece, pixels, 24 * 4, .bgra32, src, case.dest, land));
            const shrinks = src.width() > case.dest.width() or src.height() > case.dest.height();
            for (0..40) |row| for (0..64) |column| {
                const x: i32 = @intCast(column);
                const y: i32 = @intCast(row);
                const old = wordAt(&before, pitch, column, row);
                var expected = old;
                if (x >= case.piece.min_x and x < case.piece.max_x and y >= case.piece.min_y and y < case.piece.max_y) {
                    const pen = if (shrinks)
                        blits.sampleOver(pixels, 24 * 4, .bgra32, src, blits.spanOf(x, case.dest.min_x, case.dest.width(), src.min_x, src.width()), blits.spanOf(y, case.dest.min_y, case.dest.height(), src.min_y, src.height()))
                    else
                        blits.sampleBetween(pixels, 24 * 4, .bgra32, src, blits.sourceOf(x, case.dest.min_x, case.dest.width(), src.min_x, src.width()), blits.sourceOf(y, case.dest.min_y, case.dest.height(), src.min_y, src.height()));
                    expected = if (land == .store) pen else drawing.over(pen, old);
                }
                try testing.expectEqual(expected, wordAt(&memory, pitch, column, row));
            };
        }
    }

    // Through the calls: BitMapScale stores each pixel, ScalePixelArray
    // lays it by its coverage.
    var source = rtg.Surface{ .pixels = @ptrCast(&picture), .width = 24, .height = 16, .pitch = 24 * 4, .size_bytes = @sizeOf(@TypeOf(picture)), .format = .bgra32 };
    const tags = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) }, .{ .tag = graphics.RPTAG_Smooth, .data = 1 }, .{} };
    const rp = base(gb).CreateRastPortTagList(&tags) orelse return error.NoRastPort;
    const dest = cases[0].dest;
    prng.random().bytes(&memory);
    before = memory;
    base(gb).BitMapScale(&source, &src, rp, &dest);
    const stored = blits.sampleBetween(pixels, 24 * 4, .bgra32, src, blits.sourceOf(30, dest.min_x, dest.width(), src.min_x, src.width()), blits.sourceOf(20, dest.min_y, dest.height(), src.min_y, src.height()));
    try testing.expectEqual(stored, wordAt(&memory, pitch, 30, 20));
    before = memory;
    base(gb).ScalePixelArray(rp, pixels, 24 * 4, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &src, &dest);
    try testing.expectEqual(drawing.over(stored, wordAt(&before, pitch, 30, 20)), wordAt(&memory, pitch, 30, 20));
    base(gb).FreeRastPort(rp);
}

test "TilePixelArray: each copy as ScalePixelArray puts one down where the tiling lays it, only within the rectangle" {
    const gb = try setUp();
    defer kexec.deinit();

    const pitch = 64 * 4;
    var tiled: [pitch * 48]u8 align(64) = undefined;
    var copied: [tiled.len]u8 align(64) = undefined;
    var picture: [9 * 7]u32 = undefined;
    var prng = std.Random.DefaultPrng.init(60);
    prng.random().bytes(std.mem.sliceAsBytes(&picture));
    // Some pixels that cover fully and some that cover nothing.
    for (0..9) |i| {
        picture[i * 7] |= 0xFF00_0000;
        picture[i * 5 + 3] &= 0x00FF_FFFF;
    }
    const pixels: [*]const u8 = @ptrCast(&picture);
    const bgra32 = @intFromEnum(rtg.bitmaps.PixelFormat.bgra32);
    // Seven by five of the nine by seven.
    const src = graphics.Rect{ .min_x = 1, .min_y = 1, .max_x = 8, .max_y = 6 };
    var tiled_surface = rtg.Surface{ .pixels = &tiled, .width = 64, .height = 48, .pitch = pitch, .size_bytes = tiled.len, .format = .bgra32 };
    var copied_surface = rtg.Surface{ .pixels = &copied, .width = 64, .height = 48, .pitch = pitch, .size_bytes = copied.len, .format = .bgra32 };

    const u = 64;
    const Case = struct { tiling: graphics.Tiling, area: graphics.Rect };
    const cases = [_]Case{
        // At its own size both ways, from a corner off the rectangle.
        .{ .tiling = .{ .x = 3 * u + 20, .y = -5 * u + 7, .width = 7 * u, .height = 5 * u, .step_x = 7 * u, .step_y = 5 * u }, .area = .{ .min_x = 2, .min_y = 1, .max_x = 60, .max_y = 45 } },
        // Made larger by fractions of a pixel: two widths and two heights.
        .{ .tiling = .{ .x = -37, .y = 11, .width = 10 * u + 23, .height = 7 * u + 50, .step_x = 10 * u + 23, .step_y = 7 * u + 50 }, .area = .{ .max_x = 64, .max_y = 48 } },
        // Made smaller, and spaced: room between the copies.
        .{ .tiling = .{ .x = 5 * u, .y = 3 * u + 40, .width = 4 * u + 10, .height = 3 * u, .step_x = 6 * u + 33, .step_y = 5 * u }, .area = .{ .min_x = 4, .min_y = 2, .max_x = 57, .max_y = 40 } },
        // One copy across; down, a step shorter than a copy is the copy.
        .{ .tiling = .{ .x = 20 * u + 32, .width = 7 * u, .height = 5 * u, .step_y = 2 * u }, .area = .{ .min_y = 3, .max_x = 64, .max_y = 47 } },
        // Copies of less than a pixel across, and of a little more down.
        .{ .tiling = .{ .x = 7, .y = 3, .width = 40, .height = 70, .step_x = 40, .step_y = 70 }, .area = .{ .min_x = 10, .min_y = 10, .max_x = 30, .max_y = 25 } },
        // Copies too large to be made once, each drawn by itself and cut.
        .{ .tiling = .{ .x = 2 * u + 5, .y = -1000 * u + 13, .width = 5 * u + 17, .height = 3300 * u, .step_x = 5 * u + 47 }, .area = .{ .min_x = 5, .min_y = 6, .max_x = 50, .max_y = 40 } },
    };
    const clips = [_]?graphics.Rect{ null, .{ .min_x = 9, .min_y = 4, .max_x = 41, .max_y = 30 } };
    for (cases) |case| for ([_]bool{ false, true }) |smooth| for (clips) |clip| {
        prng.random().bytes(&tiled);
        copied = tiled;
        const shown = if (clip) |c| graphics.Rect.intersect(case.area, c) else case.area;
        const tiler = base(gb).CreateRastPortTagList(&[_]TagItem{
            .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&tiled_surface) },
            .{ .tag = graphics.RPTAG_Smooth, .data = @intFromBool(smooth) },
            .{ .tag = if (clip != null) graphics.RPTAG_ClipRect else sdk.utility.TAG_IGNORE, .data = if (clip) |*c| @intFromPtr(c) else 0 },
            .{},
        }) orelse return error.NoRastPort;
        defer base(gb).FreeRastPort(tiler);
        base(gb).TilePixelArray(tiler, pixels, 9 * 4, bgra32, &src, &case.tiling, &case.area);

        // The copies one by one, the rectangle the clip.
        const copier = base(gb).CreateRastPortTagList(&[_]TagItem{
            .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&copied_surface) },
            .{ .tag = graphics.RPTAG_Smooth, .data = @intFromBool(smooth) },
            .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&shown) },
            .{},
        }) orelse return error.NoRastPort;
        defer base(gb).FreeRastPort(copier);
        const t = case.tiling;
        const step_x: i64 = if (t.step_x <= 0) 0 else @max(t.step_x, t.width);
        const step_y: i64 = if (t.step_y <= 0) 0 else @max(t.step_y, t.height);
        var n: i64 = -100;
        while (n <= 100) : (n += 1) {
            if (step_y == 0 and n != 0) continue;
            var m: i64 = -100;
            while (m <= 100) : (m += 1) {
                if (step_x == 0 and m != 0) continue;
                const copy = graphics.Rect{
                    .min_x = nearestPixel(t.x + m * step_x),
                    .min_y = nearestPixel(t.y + n * step_y),
                    .max_x = nearestPixel(t.x + m * step_x + t.width),
                    .max_y = nearestPixel(t.y + n * step_y + t.height),
                };
                if (copy.isEmpty() or graphics.Rect.intersect(copy, shown).isEmpty()) continue;
                base(gb).ScalePixelArray(copier, pixels, 9 * 4, bgra32, &src, &copy);
            }
        }
        try testing.expectEqualSlices(u8, &copied, &tiled);
    };

    // Copies of no size are no copies; an empty rectangle is nothing to do.
    var err: i32 = 0;
    const rp = base(gb).CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&tiled_surface) }, .{} }) orelse return error.NoRastPort;
    defer base(gb).FreeRastPort(rp);
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&err) }, .{} };
    copied = tiled;
    base(gb).TilePixelArray(rp, pixels, 9 * 4, bgra32, &src, &.{ .width = 0, .height = 5 * u, .step_x = 7 * u }, &.{ .max_x = 64, .max_y = 48 });
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(graphics.GERR_BAD_SIZE, err);
    base(gb).TilePixelArray(rp, pixels, 9 * 4, bgra32, &src, &.{ .width = 7 * u, .height = 5 * u, .step_x = 7 * u }, &.{ .min_x = 8, .max_x = 8, .max_y = 48 });
    base(gb).GetRPAttrs(rp, &ask);
    try testing.expectEqual(graphics.GERR_OK, err);
    try testing.expectEqualSlices(u8, &copied, &tiled);
}

/// A place in 64ths of a pixel as the nearest whole pixel, a half up:
/// where `TilePixelArray` puts a copy's edge.
fn nearestPixel(at: i64) i32 {
    return @intCast(@divFloor(at + 32, 64));
}

/// The cut of a text set in a column (`text/_column.zig`), asked of
/// unicode.library as the machine asks it.
const _column = @import("text/_column.zig");

/// A font that has a form for a column of the corner bracket alone.
const ColumnForms = struct {
    asked: *u32,

    pub fn columnForm(forms: ColumnForms, cluster: []const u8) bool {
        forms.asked.* += 1;
        return sdk.utility.utf8.read(cluster).char == 0x300C;
    }
};

test "a text in a column, cut: a mixed text's ideographs and kana upright, Latin turned, a Tr character by the font's forms" {
    const ub = try kunicode.setUpForTests();
    defer kexec.deinit();
    var asked: u32 = 0;
    const forms = ColumnForms{ .asked = &asked };
    // 漢字 (U), "ab" (R), ー (Tr, no form), 「 (Tr, a form), 。 (Tu).
    const text = "\u{6F22}\u{5B57}ab\u{30FC}\u{300C}\u{3002}";
    var stretches = _column.cut(ub, text, .mixed, forms);
    try testing.expectEqual(_column.Stretch{ .start = 0, .end = 6, .upright = true }, stretches.next().?);
    try testing.expectEqual(_column.Stretch{ .start = 6, .end = 11, .upright = false }, stretches.next().?);
    try testing.expectEqual(_column.Stretch{ .start = 11, .end = 17, .upright = true }, stretches.next().?);
    try testing.expect(stretches.next() == null);
    // Each Tr character asked once.
    try testing.expectEqual(@as(u32, 2), asked);

    // A mark stands with its letter: é turned whole, a Latin letter
    // with a mark that is itself U is still turned.
    stretches = _column.cut(ub, "e\u{301}\u{6F22}", .mixed, forms);
    try testing.expectEqual(_column.Stretch{ .start = 0, .end = 3, .upright = false }, stretches.next().?);
    try testing.expectEqual(_column.Stretch{ .start = 3, .end = 6, .upright = true }, stretches.next().?);

    // Upright and sideways: one stretch, and nothing asked.
    asked = 0;
    stretches = _column.cut(ub, text, .upright, forms);
    try testing.expectEqual(_column.Stretch{ .start = 0, .end = text.len, .upright = true }, stretches.next().?);
    try testing.expect(stretches.next() == null);
    stretches = _column.cut(ub, text, .sideways_left, forms);
    try testing.expectEqual(_column.Stretch{ .start = 0, .end = text.len, .upright = false }, stretches.next().?);
    try testing.expectEqual(@as(u32, 0), asked);
    // Nothing for no text, and a byte that is no UTF-8 stands as U+FFFD
    // does: upright.
    stretches = _column.cut(ub, "", .mixed, forms);
    try testing.expect(stretches.next() == null);
    stretches = _column.cut(ub, "a\xFF", .mixed, forms);
    try testing.expectEqual(_column.Stretch{ .start = 0, .end = 1, .upright = false }, stretches.next().?);
    try testing.expectEqual(_column.Stretch{ .start = 1, .end = 2, .upright = true }, stretches.next().?);
}
