// SPDX-License-Identifier: MPL-2.0
//! graphics.library's jump table: every `lvo<Name>` wrapper, the table of
//! them in slot order, and the checks that hold the table to the SDK's
//! contract - the signatures and the documented LVOs at compile time, the
//! slots and the forwarding in the tests at the end.
//!
//! Each wrapper is the slot a caller reaches through the table. It hands
//! the work to the call - a file of its own in the folder for its
//! category - with the library's base first.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const vec = exec.vec;
const graphics_base = @import("graphics_base.zig");
const GraphicsBase = graphics_base.GraphicsBase;

const CreateRastPortTagList = @import("rastport/createrastporttaglist.zig").CreateRastPortTagList;
const FreeRastPort = @import("rastport/freerastport.zig").FreeRastPort;
const RectFill = @import("draw/rectfill.zig").RectFill;
const SetRPAttrs = @import("rastport/setrpattrs.zig").SetRPAttrs;
const GetRPAttrs = @import("rastport/getrpattrs.zig").GetRPAttrs;
const AllocBitMapTagList = @import("bitmap/allocbitmaptaglist.zig").AllocBitMapTagList;
const FreeBitMap = @import("bitmap/freebitmap.zig").FreeBitMap;
const BltRastPort = @import("blit/bltrastport.zig").BltRastPort;
const Move = @import("draw/move.zig").Move;
const Draw = @import("draw/draw.zig").Draw;
const WritePixel = @import("draw/writepixel.zig").WritePixel;
const ReadPixel = @import("draw/readpixel.zig").ReadPixel;
const DrawHLine = @import("draw/drawhline.zig").DrawHLine;
const DrawVLine = @import("draw/drawvline.zig").DrawVLine;
const DrawRect = @import("draw/drawrect.zig").DrawRect;
const DrawCircle = @import("draw/drawcircle.zig").DrawCircle;
const DrawEllipse = @import("draw/drawellipse.zig").DrawEllipse;
const DrawArc = @import("draw/drawarc.zig").DrawArc;
const DrawPoly = @import("draw/drawpoly.zig").DrawPoly;
const InitArea = @import("area/initarea.zig").InitArea;
const AreaMove = @import("area/areamove.zig").AreaMove;
const AreaDraw = @import("area/areadraw.zig").AreaDraw;
const AreaEllipse = @import("area/areaellipse.zig").AreaEllipse;
const AreaCircle = @import("area/areacircle.zig").AreaCircle;
const AreaArc = @import("area/areaarc.zig").AreaArc;
const AreaEnd = @import("area/areaend.zig").AreaEnd;
const OpenFont = @import("text/openfont.zig").OpenFont;
const CloseFont = @import("text/closefont.zig").CloseFont;
const Text = @import("text/text.zig").Text;
const TextLength = @import("text/textlength.zig").TextLength;
const BltTemplate = @import("blit/blttemplate.zig").BltTemplate;
const BltPattern = @import("blit/bltpattern.zig").BltPattern;
const BltMaskRastPort = @import("blit/bltmaskrastport.zig").BltMaskRastPort;
const BltBitMap = @import("blit/bltbitmap.zig").BltBitMap;
const BltBitMapRastPort = @import("blit/bltbitmaprastport.zig").BltBitMapRastPort;
const BltMaskBitMapRastPort = @import("blit/bltmaskbitmaprastport.zig").BltMaskBitMapRastPort;
const BitMapScale = @import("blit/bitmapscale.zig").BitMapScale;
const TextExtent = @import("text/textextent.zig").TextExtent;
const TextFit = @import("text/textfit.zig").TextFit;
const AddFont = @import("text/addfont.zig").AddFont;
const RemFont = @import("text/remfont.zig").RemFont;
const FontExtent = @import("text/fontextent.zig").FontExtent;
const AskSoftStyle = @import("text/asksoftstyle.zig").AskSoftStyle;
const SetSoftStyle = @import("text/setsoftstyle.zig").SetSoftStyle;
const GraphicsErrorText = @import("errors/graphicserrortext.zig").GraphicsErrorText;
const NewRegion = @import("region/newregion.zig").NewRegion;
const DisposeRegion = @import("region/disposeregion.zig").DisposeRegion;
const ClearRegion = @import("region/clearregion.zig").ClearRegion;
const PointInRegion = @import("region/pointinregion.zig").PointInRegion;
const OffsetRegion = @import("region/offsetregion.zig").OffsetRegion;
const OrRectRegion = @import("region/orrectregion.zig").OrRectRegion;
const AndRectRegion = @import("region/andrectregion.zig").AndRectRegion;
const ClearRectRegion = @import("region/clearrectregion.zig").ClearRectRegion;
const XorRectRegion = @import("region/xorrectregion.zig").XorRectRegion;
const OrRegionRegion = @import("region/orregionregion.zig").OrRegionRegion;
const AndRegionRegion = @import("region/andregionregion.zig").AndRegionRegion;
const SubRegionRegion = @import("region/subregionregion.zig").SubRegionRegion;
const XorRegionRegion = @import("region/xorregionregion.zig").XorRegionRegion;
const RegionRectangles = @import("region/regionrectangles.zig").RegionRectangles;
const ScrollRaster = @import("blit/scrollraster.zig").ScrollRaster;
const EraseRect = @import("rastport/eraserect.zig").EraseRect;
const WritePixelArray = @import("blit/writepixelarray.zig").WritePixelArray;
const BlendPixelArray = @import("blit/blendpixelarray.zig").BlendPixelArray;
const ScalePixelArray = @import("blit/scalepixelarray.zig").ScalePixelArray;
const FillRoundRect = @import("draw/fillroundrect.zig").FillRoundRect;
const DrawRoundRect = @import("draw/drawroundrect.zig").DrawRoundRect;
const FillArc = @import("draw/fillarc.zig").FillArc;
const BltCoverBitMapRastPort = @import("blit/bltcoverbitmaprastport.zig").BltCoverBitMapRastPort;
const BlurCoverage = @import("bitmap/blurcoverage.zig").BlurCoverage;
const TextFitted = @import("text/textfitted.zig").TextFitted;
const TextOffsetToX = @import("text/textoffsettox.zig").TextOffsetToX;
const TextXToOffset = @import("text/textxtooffset.zig").TextXToOffset;
const BltBitMapRects = @import("blit/bltbitmaprects.zig").BltBitMapRects;
const BlendBitMapPixels = @import("blit/blendbitmappixels.zig").BlendBitMapPixels;
const BlendBitMapRect = @import("blit/blendbitmaprect.zig").BlendBitMapRect;
const TilePixelArray = @import("blit/tilepixelarray.zig").TilePixelArray;
const TextGlyphs = @import("text/textglyphs.zig").TextGlyphs;
const TextLength64 = @import("text/textlength64.zig").TextLength64;
const DrawRoundBevel = @import("draw/drawroundbevel.zig").DrawRoundBevel;
const WriteYUVPixelArray = @import("blit/writeyuvpixelarray.zig").WriteYUVPixelArray;
const ScaleYUVPixelArray = @import("blit/scaleyuvpixelarray.zig").ScaleYUVPixelArray;
const WriteLUTPixelArray = @import("blit/writelutpixelarray.zig").WriteLUTPixelArray;
const BeginDraw = @import("draw/begindraw.zig").BeginDraw;
const EndDraw = @import("draw/enddraw.zig").EndDraw;
const WeighTAMatch = @import("text/weightamatch.zig").WeighTAMatch;
const AskFont = @import("text/askfont.zig").AskFont;
const LockFonts = @import("text/lockfonts.zig").LockFonts;
const NextFont = @import("text/nextfont.zig").NextFont;
const UnlockFonts = @import("text/unlockfonts.zig").UnlockFonts;
const AttemptRemFont = @import("text/attemptremfont.zig").AttemptRemFont;
const FontRows = @import("text/fontrows.zig").FontRows;

/// graphics.library's interface, as the SDK generates it from
/// sdk/fd/graphics_lib.fd.
const interface = sdk.interface.graphics;
const LVO = interface.LVO;

// Every function in LVO is an lvo* function here, with the SDK's signature
// (after the base), in its slot.
comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("graphics.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(50_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "graphics.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`: every
/// call of the table.
const contract_files = [_][]const u8{
    @embedFile("rastport/createrastporttaglist.zig"),
    @embedFile("rastport/freerastport.zig"),
    @embedFile("draw/rectfill.zig"),
    @embedFile("rastport/setrpattrs.zig"),
    @embedFile("rastport/getrpattrs.zig"),
    @embedFile("bitmap/allocbitmaptaglist.zig"),
    @embedFile("bitmap/freebitmap.zig"),
    @embedFile("blit/bltrastport.zig"),
    @embedFile("draw/move.zig"),
    @embedFile("draw/draw.zig"),
    @embedFile("draw/writepixel.zig"),
    @embedFile("draw/readpixel.zig"),
    @embedFile("draw/drawhline.zig"),
    @embedFile("draw/drawvline.zig"),
    @embedFile("draw/drawrect.zig"),
    @embedFile("draw/drawcircle.zig"),
    @embedFile("draw/drawellipse.zig"),
    @embedFile("draw/drawarc.zig"),
    @embedFile("draw/drawpoly.zig"),
    @embedFile("area/initarea.zig"),
    @embedFile("area/areamove.zig"),
    @embedFile("area/areadraw.zig"),
    @embedFile("area/areaellipse.zig"),
    @embedFile("area/areacircle.zig"),
    @embedFile("area/areaarc.zig"),
    @embedFile("area/areaend.zig"),
    @embedFile("text/openfont.zig"),
    @embedFile("text/closefont.zig"),
    @embedFile("text/text.zig"),
    @embedFile("text/textlength.zig"),
    @embedFile("blit/blttemplate.zig"),
    @embedFile("blit/writepixelarray.zig"),
    @embedFile("blit/writelutpixelarray.zig"),
    @embedFile("blit/writeyuvpixelarray.zig"),
    @embedFile("blit/scaleyuvpixelarray.zig"),
    @embedFile("blit/bltpattern.zig"),
    @embedFile("blit/bltmaskrastport.zig"),
    @embedFile("blit/bltbitmap.zig"),
    @embedFile("blit/bltbitmaprastport.zig"),
    @embedFile("blit/bltmaskbitmaprastport.zig"),
    @embedFile("blit/bitmapscale.zig"),
    @embedFile("text/textextent.zig"),
    @embedFile("text/textfit.zig"),
    @embedFile("text/addfont.zig"),
    @embedFile("text/remfont.zig"),
    @embedFile("text/fontextent.zig"),
    @embedFile("text/asksoftstyle.zig"),
    @embedFile("text/setsoftstyle.zig"),
    @embedFile("errors/graphicserrortext.zig"),
    @embedFile("region/newregion.zig"),
    @embedFile("region/disposeregion.zig"),
    @embedFile("region/clearregion.zig"),
    @embedFile("region/pointinregion.zig"),
    @embedFile("region/offsetregion.zig"),
    @embedFile("region/orrectregion.zig"),
    @embedFile("region/andrectregion.zig"),
    @embedFile("region/clearrectregion.zig"),
    @embedFile("region/xorrectregion.zig"),
    @embedFile("region/orregionregion.zig"),
    @embedFile("region/andregionregion.zig"),
    @embedFile("region/subregionregion.zig"),
    @embedFile("region/xorregionregion.zig"),
    @embedFile("region/regionrectangles.zig"),
    @embedFile("blit/scrollraster.zig"),
    @embedFile("rastport/eraserect.zig"),
    @embedFile("draw/begindraw.zig"),
    @embedFile("draw/enddraw.zig"),
    @embedFile("text/weightamatch.zig"),
    @embedFile("text/askfont.zig"),
    @embedFile("text/lockfonts.zig"),
    @embedFile("text/nextfont.zig"),
    @embedFile("text/unlockfonts.zig"),
    @embedFile("text/attemptremfont.zig"),
    @embedFile("text/fontrows.zig"),
    @embedFile("draw/fillroundrect.zig"),
    @embedFile("draw/drawroundrect.zig"),
    @embedFile("draw/fillarc.zig"),
    @embedFile("blit/bltcoverbitmaprastport.zig"),
    @embedFile("bitmap/blurcoverage.zig"),
    @embedFile("text/textfitted.zig"),
    @embedFile("text/textoffsettox.zig"),
    @embedFile("text/textxtooffset.zig"),
    @embedFile("blit/bltbitmaprects.zig"),
    @embedFile("blit/blendbitmappixels.zig"),
    @embedFile("blit/blendbitmaprect.zig"),
    @embedFile("blit/tilepixelarray.zig"),
    @embedFile("text/textglyphs.zig"),
    @embedFile("text/textlength64.zig"),
    @embedFile("draw/drawroundbevel.zig"),
    @embedFile("blit/blendpixelarray.zig"),
    @embedFile("blit/scalepixelarray.zig"),
};

fn lvoCreateRastPortTagList(gb: *GraphicsBase, tags: ?[*]const TagItem) callconv(.c) ?*graphics.RastPort {
    return @ptrCast(CreateRastPortTagList(gb, tags));
}
fn lvoFreeRastPort(gb: *GraphicsBase, rp: ?*graphics.RastPort) callconv(.c) void {
    FreeRastPort(gb, @ptrCast(@alignCast(rp)));
}
fn lvoRectFill(gb: *GraphicsBase, rp: *graphics.RastPort, area: *const graphics.Rect) callconv(.c) void {
    RectFill(gb, @ptrCast(@alignCast(rp)), area);
}
fn lvoSetRPAttrs(gb: *GraphicsBase, rp: *graphics.RastPort, tags: ?[*]const TagItem) callconv(.c) void {
    SetRPAttrs(gb, @ptrCast(@alignCast(rp)), tags);
}
fn lvoGetRPAttrs(gb: *GraphicsBase, rp: *graphics.RastPort, tags: ?[*]const TagItem) callconv(.c) void {
    GetRPAttrs(gb, @ptrCast(@alignCast(rp)), tags);
}
fn lvoAllocBitMapTagList(gb: *GraphicsBase, tags: ?[*]const TagItem) callconv(.c) ?*rtg.Surface {
    return @ptrCast(AllocBitMapTagList(gb, tags));
}
fn lvoFreeBitMap(gb: *GraphicsBase, bitmap: ?*rtg.Surface) callconv(.c) void {
    FreeBitMap(gb, @ptrCast(@alignCast(bitmap)));
}
fn lvoBltRastPort(gb: *GraphicsBase, src: *graphics.RastPort, dest: *graphics.RastPort, area: *const graphics.Rect, dest_x: i32, dest_y: i32) callconv(.c) void {
    BltRastPort(gb, @ptrCast(@alignCast(src)), @ptrCast(@alignCast(dest)), area, dest_x, dest_y);
}
fn lvoMove(gb: *GraphicsBase, rp: *graphics.RastPort, x: i32, y: i32) callconv(.c) void {
    Move(gb, @ptrCast(@alignCast(rp)), x, y);
}
fn lvoDraw(gb: *GraphicsBase, rp: *graphics.RastPort, x: i32, y: i32) callconv(.c) void {
    Draw(gb, @ptrCast(@alignCast(rp)), x, y);
}
fn lvoWritePixel(gb: *GraphicsBase, rp: *graphics.RastPort, x: i32, y: i32) callconv(.c) void {
    WritePixel(gb, @ptrCast(@alignCast(rp)), x, y);
}
fn lvoReadPixel(gb: *GraphicsBase, rp: *graphics.RastPort, x: i32, y: i32, out: *graphics.Pen) callconv(.c) bool {
    return ReadPixel(gb, @ptrCast(@alignCast(rp)), x, y, out);
}
fn lvoDrawHLine(gb: *GraphicsBase, rp: *graphics.RastPort, x: i32, y: i32, length: i32) callconv(.c) void {
    DrawHLine(gb, @ptrCast(@alignCast(rp)), x, y, length);
}
fn lvoDrawVLine(gb: *GraphicsBase, rp: *graphics.RastPort, x: i32, y: i32, length: i32) callconv(.c) void {
    DrawVLine(gb, @ptrCast(@alignCast(rp)), x, y, length);
}
fn lvoDrawRect(gb: *GraphicsBase, rp: *graphics.RastPort, area: *const graphics.Rect) callconv(.c) void {
    DrawRect(gb, @ptrCast(@alignCast(rp)), area);
}
fn lvoDrawCircle(gb: *GraphicsBase, rp: *graphics.RastPort, cx: i32, cy: i32, radius: i32) callconv(.c) void {
    DrawCircle(gb, @ptrCast(@alignCast(rp)), cx, cy, radius);
}
fn lvoDrawEllipse(gb: *GraphicsBase, rp: *graphics.RastPort, cx: i32, cy: i32, rx: i32, ry: i32) callconv(.c) void {
    DrawEllipse(gb, @ptrCast(@alignCast(rp)), cx, cy, rx, ry);
}
fn lvoDrawArc(gb: *GraphicsBase, rp: *graphics.RastPort, cx: i32, cy: i32, radius: i32, from: i32, to: i32) callconv(.c) void {
    DrawArc(gb, @ptrCast(@alignCast(rp)), cx, cy, radius, from, to);
}
fn lvoDrawPoly(gb: *GraphicsBase, rp: *graphics.RastPort, count: u32, points: [*]const graphics.Point) callconv(.c) void {
    DrawPoly(gb, @ptrCast(@alignCast(rp)), count, points);
}
fn lvoInitArea(gb: *GraphicsBase, rp: *graphics.RastPort, max_points: u32) callconv(.c) bool {
    return InitArea(gb, @ptrCast(@alignCast(rp)), max_points);
}
fn lvoAreaMove(gb: *GraphicsBase, rp: *graphics.RastPort, x: i32, y: i32) callconv(.c) bool {
    return AreaMove(gb, @ptrCast(@alignCast(rp)), x, y);
}
fn lvoAreaDraw(gb: *GraphicsBase, rp: *graphics.RastPort, x: i32, y: i32) callconv(.c) bool {
    return AreaDraw(gb, @ptrCast(@alignCast(rp)), x, y);
}
fn lvoAreaEllipse(gb: *GraphicsBase, rp: *graphics.RastPort, cx: i32, cy: i32, rx: i32, ry: i32) callconv(.c) bool {
    return AreaEllipse(gb, @ptrCast(@alignCast(rp)), cx, cy, rx, ry);
}
fn lvoAreaCircle(gb: *GraphicsBase, rp: *graphics.RastPort, cx: i32, cy: i32, radius: i32) callconv(.c) bool {
    return AreaCircle(gb, @ptrCast(@alignCast(rp)), cx, cy, radius);
}
fn lvoAreaArc(gb: *GraphicsBase, rp: *graphics.RastPort, cx: i32, cy: i32, radius: i32, from: i32, to: i32) callconv(.c) bool {
    return AreaArc(gb, @ptrCast(@alignCast(rp)), cx, cy, radius, from, to);
}
fn lvoAreaEnd(gb: *GraphicsBase, rp: *graphics.RastPort) callconv(.c) bool {
    return AreaEnd(gb, @ptrCast(@alignCast(rp)));
}
fn lvoOpenFont(gb: *GraphicsBase, text_attr: *const graphics.TextAttr) callconv(.c) ?*graphics.TextFont {
    return OpenFont(gb, text_attr);
}
fn lvoCloseFont(gb: *GraphicsBase, font: ?*graphics.TextFont) callconv(.c) void {
    CloseFont(gb, @ptrCast(@alignCast(font)));
}
fn lvoText(gb: *GraphicsBase, rp: *graphics.RastPort, string: [*]const u8, count: u32) callconv(.c) void {
    Text(gb, @ptrCast(@alignCast(rp)), string, count);
}
fn lvoTextLength(gb: *GraphicsBase, rp: *graphics.RastPort, string: [*]const u8, count: u32) callconv(.c) i32 {
    return TextLength(gb, @ptrCast(@alignCast(rp)), string, count);
}
fn lvoBltTemplate(gb: *GraphicsBase, rp: *graphics.RastPort, bits: [*]const u8, pitch: u32, src_x: i32, src_y: i32, area: *const graphics.Rect) callconv(.c) void {
    BltTemplate(gb, @ptrCast(@alignCast(rp)), bits, pitch, src_x, src_y, area);
}
fn lvoBltPattern(gb: *GraphicsBase, rp: *graphics.RastPort, bits: [*]const u8, pitch: u32, width: u32, height: u32, area: *const graphics.Rect) callconv(.c) void {
    BltPattern(gb, @ptrCast(@alignCast(rp)), bits, pitch, width, height, area);
}
fn lvoBltMaskRastPort(gb: *GraphicsBase, src: *graphics.RastPort, dest: *graphics.RastPort, area: *const graphics.Rect, dest_x: i32, dest_y: i32, mask: [*]const u8, mask_pitch: u32) callconv(.c) void {
    BltMaskRastPort(gb, @ptrCast(@alignCast(src)), @ptrCast(@alignCast(dest)), area, dest_x, dest_y, mask, mask_pitch);
}
fn lvoBltBitMap(gb: *GraphicsBase, src: *const rtg.Surface, src_x: i32, src_y: i32, dest: *rtg.Surface, dest_x: i32, dest_y: i32, width: i32, height: i32) callconv(.c) i32 {
    return BltBitMap(gb, src, src_x, src_y, dest, dest_x, dest_y, width, height);
}
fn lvoBltBitMapRastPort(gb: *GraphicsBase, src: *const rtg.Surface, src_x: i32, src_y: i32, dest: *graphics.RastPort, dest_x: i32, dest_y: i32, width: i32, height: i32) callconv(.c) void {
    BltBitMapRastPort(gb, src, src_x, src_y, @ptrCast(@alignCast(dest)), dest_x, dest_y, width, height);
}
fn lvoBltMaskBitMapRastPort(gb: *GraphicsBase, src: *const rtg.Surface, src_x: i32, src_y: i32, dest: *graphics.RastPort, dest_x: i32, dest_y: i32, width: i32, height: i32, mask: [*]const u8, mask_pitch: u32) callconv(.c) void {
    BltMaskBitMapRastPort(gb, src, src_x, src_y, @ptrCast(@alignCast(dest)), dest_x, dest_y, width, height, mask, mask_pitch);
}
fn lvoBitMapScale(gb: *GraphicsBase, src: *const rtg.Surface, src_area: *const graphics.Rect, dest: *graphics.RastPort, dest_area: *const graphics.Rect) callconv(.c) void {
    BitMapScale(gb, src, src_area, @ptrCast(@alignCast(dest)), dest_area);
}
fn lvoTextExtent(gb: *GraphicsBase, rp: *graphics.RastPort, string: [*]const u8, count: u32, out: *graphics.TextExtent) callconv(.c) void {
    TextExtent(gb, @ptrCast(@alignCast(rp)), string, count, out);
}
fn lvoTextFit(gb: *GraphicsBase, rp: *graphics.RastPort, string: [*]const u8, count: u32, out: *graphics.TextExtent, constraining: ?*const graphics.TextExtent, direction: i32, width: i32, height: i32) callconv(.c) u32 {
    return TextFit(gb, @ptrCast(@alignCast(rp)), string, count, out, constraining, direction, width, height);
}
fn lvoAddFont(gb: *GraphicsBase, font: *graphics.TextFont) callconv(.c) bool {
    return AddFont(gb, @ptrCast(@alignCast(font)));
}
fn lvoRemFont(gb: *GraphicsBase, font: *graphics.TextFont) callconv(.c) bool {
    return RemFont(gb, @ptrCast(@alignCast(font)));
}
fn lvoFontExtent(gb: *GraphicsBase, font: *graphics.TextFont, out: *graphics.FontExtent) callconv(.c) void {
    FontExtent(gb, @ptrCast(@alignCast(font)), out);
}
fn lvoAskSoftStyle(gb: *GraphicsBase, rp: *graphics.RastPort) callconv(.c) u32 {
    return AskSoftStyle(gb, @ptrCast(@alignCast(rp)));
}
fn lvoSetSoftStyle(gb: *GraphicsBase, rp: *graphics.RastPort, style: u32, enable: u32) callconv(.c) u32 {
    return SetSoftStyle(gb, @ptrCast(@alignCast(rp)), style, enable);
}
fn lvoGraphicsErrorText(gb: *GraphicsBase, code: i32) callconv(.c) [*:0]const u8 {
    return GraphicsErrorText(gb, code);
}
fn lvoNewRegion(gb: *GraphicsBase) callconv(.c) ?*graphics.Region {
    return @ptrCast(NewRegion(gb));
}
fn lvoDisposeRegion(gb: *GraphicsBase, region: ?*graphics.Region) callconv(.c) void {
    DisposeRegion(gb, @ptrCast(@alignCast(region)));
}
fn lvoClearRegion(gb: *GraphicsBase, region: *graphics.Region) callconv(.c) void {
    ClearRegion(gb, @ptrCast(@alignCast(region)));
}
fn lvoPointInRegion(gb: *GraphicsBase, region: *graphics.Region, x: i32, y: i32) callconv(.c) bool {
    return PointInRegion(gb, @ptrCast(@alignCast(region)), x, y);
}
fn lvoOffsetRegion(gb: *GraphicsBase, region: *graphics.Region, dx: i32, dy: i32) callconv(.c) void {
    OffsetRegion(gb, @ptrCast(@alignCast(region)), dx, dy);
}
fn lvoOrRectRegion(gb: *GraphicsBase, region: *graphics.Region, rect: *const graphics.Rect) callconv(.c) bool {
    return OrRectRegion(gb, @ptrCast(@alignCast(region)), rect);
}
fn lvoAndRectRegion(gb: *GraphicsBase, region: *graphics.Region, rect: *const graphics.Rect) callconv(.c) bool {
    return AndRectRegion(gb, @ptrCast(@alignCast(region)), rect);
}
fn lvoClearRectRegion(gb: *GraphicsBase, region: *graphics.Region, rect: *const graphics.Rect) callconv(.c) bool {
    return ClearRectRegion(gb, @ptrCast(@alignCast(region)), rect);
}
fn lvoXorRectRegion(gb: *GraphicsBase, region: *graphics.Region, rect: *const graphics.Rect) callconv(.c) bool {
    return XorRectRegion(gb, @ptrCast(@alignCast(region)), rect);
}
fn lvoOrRegionRegion(gb: *GraphicsBase, source: *const graphics.Region, dest: *graphics.Region) callconv(.c) bool {
    return OrRegionRegion(gb, @ptrCast(@alignCast(source)), @ptrCast(@alignCast(dest)));
}
fn lvoAndRegionRegion(gb: *GraphicsBase, source: *const graphics.Region, dest: *graphics.Region) callconv(.c) bool {
    return AndRegionRegion(gb, @ptrCast(@alignCast(source)), @ptrCast(@alignCast(dest)));
}
fn lvoSubRegionRegion(gb: *GraphicsBase, source: *const graphics.Region, dest: *graphics.Region) callconv(.c) bool {
    return SubRegionRegion(gb, @ptrCast(@alignCast(source)), @ptrCast(@alignCast(dest)));
}
fn lvoXorRegionRegion(gb: *GraphicsBase, source: *const graphics.Region, dest: *graphics.Region) callconv(.c) bool {
    return XorRegionRegion(gb, @ptrCast(@alignCast(source)), @ptrCast(@alignCast(dest)));
}
fn lvoRegionRectangles(gb: *GraphicsBase, region: *const graphics.Region, into: ?[*]graphics.Rect, max: u32) callconv(.c) u32 {
    return RegionRectangles(gb, @ptrCast(@alignCast(region)), into, max);
}
fn lvoScrollRaster(gb: *GraphicsBase, rp: *graphics.RastPort, dx: i32, dy: i32, area: *const graphics.Rect) callconv(.c) bool {
    return ScrollRaster(gb, @ptrCast(@alignCast(rp)), dx, dy, area);
}
fn lvoEraseRect(gb: *GraphicsBase, rp: *graphics.RastPort, area: *const graphics.Rect) callconv(.c) void {
    EraseRect(gb, @ptrCast(@alignCast(rp)), area);
}
fn lvoWritePixelArray(gb: *GraphicsBase, rp: *graphics.RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_x: i32, src_y: i32, area: *const graphics.Rect) callconv(.c) void {
    WritePixelArray(gb, @ptrCast(@alignCast(rp)), pixels, pitch, format, src_x, src_y, area);
}
fn lvoBlendPixelArray(gb: *GraphicsBase, rp: *graphics.RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_x: i32, src_y: i32, area: *const graphics.Rect) callconv(.c) void {
    BlendPixelArray(gb, @ptrCast(@alignCast(rp)), pixels, pitch, format, src_x, src_y, area);
}
fn lvoScalePixelArray(gb: *GraphicsBase, rp: *graphics.RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_area: *const graphics.Rect, dest_area: *const graphics.Rect) callconv(.c) void {
    ScalePixelArray(gb, @ptrCast(@alignCast(rp)), pixels, pitch, format, src_area, dest_area);
}
fn lvoFillRoundRect(gb: *GraphicsBase, rp: *graphics.RastPort, area: *const graphics.Rect, radius: u32) callconv(.c) void {
    FillRoundRect(gb, @ptrCast(@alignCast(rp)), area, radius);
}
fn lvoDrawRoundRect(gb: *GraphicsBase, rp: *graphics.RastPort, area: *const graphics.Rect, radius: u32) callconv(.c) void {
    DrawRoundRect(gb, @ptrCast(@alignCast(rp)), area, radius);
}
fn lvoFillArc(gb: *GraphicsBase, rp: *graphics.RastPort, arc: *const graphics.Arc) callconv(.c) void {
    FillArc(gb, @ptrCast(@alignCast(rp)), arc);
}
fn lvoBltCoverBitMapRastPort(gb: *GraphicsBase, src: *const rtg.Surface, src_area: *const graphics.Rect, dest: *graphics.RastPort, dest_x: i32, dest_y: i32, cover: *const graphics.Cover) callconv(.c) void {
    BltCoverBitMapRastPort(gb, src, src_area, @ptrCast(@alignCast(dest)), dest_x, dest_y, cover);
}
fn lvoBlurCoverage(gb: *GraphicsBase, cover: *rtg.Surface, area: *const graphics.Rect, radius: u32) callconv(.c) void {
    BlurCoverage(gb, cover, area, radius);
}
fn lvoTextFitted(gb: *GraphicsBase, rp: *graphics.RastPort, string: [*]const u8, count: u32, width: i32) callconv(.c) u32 {
    return TextFitted(gb, @ptrCast(@alignCast(rp)), string, count, width);
}
fn lvoDrawRoundBevel(gb: *GraphicsBase, rp: *graphics.RastPort, area: *const graphics.Rect, radius: u32, light: graphics.Pen, dark: graphics.Pen) callconv(.c) void {
    DrawRoundBevel(gb, @ptrCast(@alignCast(rp)), area, radius, light, dark);
}
fn lvoWriteYUVPixelArray(gb: *GraphicsBase, rp: *graphics.RastPort, picture: *const rtg.RtgYuv, src_x: i32, src_y: i32, area: *const graphics.Rect) callconv(.c) void {
    WriteYUVPixelArray(gb, @ptrCast(@alignCast(rp)), picture, src_x, src_y, area);
}
fn lvoScaleYUVPixelArray(gb: *GraphicsBase, rp: *graphics.RastPort, picture: *const rtg.RtgYuv, src_area: *const graphics.Rect, dest_area: *const graphics.Rect) callconv(.c) void {
    ScaleYUVPixelArray(gb, @ptrCast(@alignCast(rp)), picture, src_area, dest_area);
}
fn lvoTextOffsetToX(gb: *GraphicsBase, rp: *graphics.RastPort, string: [*]const u8, count: u32, offset: u32) callconv(.c) i32 {
    return TextOffsetToX(gb, @ptrCast(@alignCast(rp)), string, count, offset);
}
fn lvoTextXToOffset(gb: *GraphicsBase, rp: *graphics.RastPort, string: [*]const u8, count: u32, x: i32) callconv(.c) u32 {
    return TextXToOffset(gb, @ptrCast(@alignCast(rp)), string, count, x);
}
fn lvoBltBitMapRects(gb: *GraphicsBase, src: *const rtg.Surface, dest: *rtg.RtgBitMap, copies: [*]const rtg.RtgCopy, count: u32) callconv(.c) i32 {
    return BltBitMapRects(gb, src, dest, copies, count);
}
fn lvoBlendBitMapPixels(gb: *GraphicsBase, dest: *rtg.RtgBitMap, area: *const rtg.RtgRect, pixels: *const rtg.RtgPixels, alpha: u32) callconv(.c) i32 {
    return BlendBitMapPixels(gb, dest, area, pixels, alpha);
}
fn lvoBlendBitMapRect(gb: *GraphicsBase, dest: *rtg.RtgBitMap, area: *const rtg.RtgRect, pen: graphics.Pen) callconv(.c) i32 {
    return BlendBitMapRect(gb, dest, area, pen);
}
fn lvoTilePixelArray(gb: *GraphicsBase, rp: *graphics.RastPort, pixels: [*]const u8, pitch: u32, format: u32, src_area: *const graphics.Rect, tiling: *const graphics.Tiling, dest_area: *const graphics.Rect) callconv(.c) void {
    TilePixelArray(gb, @ptrCast(@alignCast(rp)), pixels, pitch, format, src_area, tiling, dest_area);
}
fn lvoTextGlyphs(gb: *GraphicsBase, rp: *graphics.RastPort, string: [*]const u8, count: u32, glyphs: ?[*]graphics.TextGlyph, room: u32) callconv(.c) u32 {
    return TextGlyphs(gb, @ptrCast(@alignCast(rp)), string, count, glyphs, room);
}
fn lvoTextLength64(gb: *GraphicsBase, rp: *graphics.RastPort, string: [*]const u8, count: u32) callconv(.c) i32 {
    return TextLength64(gb, @ptrCast(@alignCast(rp)), string, count);
}
fn lvoWriteLUTPixelArray(gb: *GraphicsBase, rp: *graphics.RastPort, pixels: [*]const u8, pitch: u32, table: [*]const graphics.Pen, src_x: i32, src_y: i32, area: *const graphics.Rect) callconv(.c) void {
    WriteLUTPixelArray(gb, @ptrCast(@alignCast(rp)), pixels, pitch, table, src_x, src_y, area);
}
fn lvoBeginDraw(gb: *GraphicsBase, rp: *graphics.RastPort) callconv(.c) void {
    return BeginDraw(gb, @ptrCast(@alignCast(rp)));
}
fn lvoEndDraw(gb: *GraphicsBase, rp: *graphics.RastPort) callconv(.c) void {
    return EndDraw(gb, @ptrCast(@alignCast(rp)));
}
fn lvoWeighTAMatch(gb: *GraphicsBase, req: *const graphics.TextAttr, target: *const graphics.TextAttr, target_tags: ?[*]const TagItem) callconv(.c) i32 {
    return WeighTAMatch(gb, req, target, target_tags);
}
fn lvoAskFont(gb: *GraphicsBase, rp: *graphics.RastPort, text_attr: *graphics.TextAttr) callconv(.c) void {
    return AskFont(gb, @ptrCast(@alignCast(rp)), text_attr);
}
fn lvoLockFonts(gb: *GraphicsBase) callconv(.c) void {
    return LockFonts(gb);
}
fn lvoNextFont(gb: *GraphicsBase, previous: ?*graphics.TextFont) callconv(.c) ?*graphics.TextFont {
    return NextFont(gb, previous);
}
fn lvoUnlockFonts(gb: *GraphicsBase) callconv(.c) void {
    return UnlockFonts(gb);
}
fn lvoAttemptRemFont(gb: *GraphicsBase, font: *graphics.TextFont) callconv(.c) bool {
    return AttemptRemFont(gb, font);
}
fn lvoFontRows(gb: *GraphicsBase, text_attr: *const graphics.TextAttr) callconv(.c) u32 {
    return FontRows(gb, text_attr);
}

/// The jump table, built from the end backwards: vector i sits at
/// `base - (i + 1) * slot_size`, so Open is LVO -4 and Expunge LVO -12.
/// Open, Close and ExtFunc are exec's standard ones; only Expunge is this
/// library's. The library's own calls are appended after these four.
/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(graphics_base.expunge),
    vec(exec.libExtFunc),
    vec(lvoCreateRastPortTagList),
    vec(lvoFreeRastPort),
    vec(lvoRectFill),
    vec(lvoSetRPAttrs),
    vec(lvoGetRPAttrs),
    vec(lvoAllocBitMapTagList),
    vec(lvoFreeBitMap),
    vec(lvoBltRastPort),
    vec(lvoMove),
    vec(lvoDraw),
    vec(lvoWritePixel),
    vec(lvoReadPixel),
    vec(lvoDrawHLine),
    vec(lvoDrawVLine),
    vec(lvoDrawRect),
    vec(lvoDrawCircle),
    vec(lvoDrawEllipse),
    vec(lvoDrawArc),
    vec(lvoDrawPoly),
    vec(lvoInitArea),
    vec(lvoAreaMove),
    vec(lvoAreaDraw),
    vec(lvoAreaEllipse),
    vec(lvoAreaCircle),
    vec(lvoAreaArc),
    vec(lvoAreaEnd),
    vec(lvoOpenFont),
    vec(lvoCloseFont),
    vec(lvoText),
    vec(lvoTextLength),
    vec(lvoBltTemplate),
    vec(lvoBltPattern),
    vec(lvoBltMaskRastPort),
    vec(lvoBltBitMap),
    vec(lvoBltBitMapRastPort),
    vec(lvoBltMaskBitMapRastPort),
    vec(lvoBitMapScale),
    vec(lvoTextExtent),
    vec(lvoTextFit),
    vec(lvoAddFont),
    vec(lvoRemFont),
    vec(lvoFontExtent),
    vec(lvoAskSoftStyle),
    vec(lvoSetSoftStyle),
    vec(lvoGraphicsErrorText),
    vec(lvoNewRegion),
    vec(lvoDisposeRegion),
    vec(lvoClearRegion),
    vec(lvoPointInRegion),
    vec(lvoOffsetRegion),
    vec(lvoOrRectRegion),
    vec(lvoAndRectRegion),
    vec(lvoClearRectRegion),
    vec(lvoXorRectRegion),
    vec(lvoOrRegionRegion),
    vec(lvoAndRegionRegion),
    vec(lvoSubRegionRegion),
    vec(lvoXorRegionRegion),
    vec(lvoRegionRectangles),
    vec(lvoScrollRaster),
    vec(lvoEraseRect),
    vec(lvoWritePixelArray),
    vec(lvoWriteLUTPixelArray),
    vec(lvoBeginDraw),
    vec(lvoEndDraw),
    vec(lvoWeighTAMatch),
    vec(lvoAskFont),
    vec(lvoLockFonts),
    vec(lvoNextFont),
    vec(lvoUnlockFonts),
    vec(lvoAttemptRemFont),
    vec(lvoFontRows),
    // Pixels laid over what is already there
    vec(lvoBlendPixelArray),
    vec(lvoScalePixelArray),
    // Shapes a widget is made of
    vec(lvoFillRoundRect),
    vec(lvoDrawRoundRect),
    vec(lvoFillArc),
    // Pixels laid over what is already there, by a coverage
    vec(lvoBltCoverBitMapRastPort),
    vec(lvoBlurCoverage),
    vec(lvoTextFitted),
    // Shapes a widget is made of, continued
    vec(lvoDrawRoundBevel),
    // Pictures in YUV, as a video decoder hands them out
    vec(lvoWriteYUVPixelArray),
    vec(lvoScaleYUVPixelArray),
    // Places in a text
    vec(lvoTextOffsetToX),
    vec(lvoTextXToOffset),
    // A board's buffer with no drawing state, by its engine or by the cores
    vec(lvoBltBitMapRects),
    vec(lvoBlendBitMapPixels),
    vec(lvoBlendBitMapRect),
    // A picture again and again
    vec(lvoTilePixelArray),
    // The glyphs of a text
    vec(lvoTextGlyphs),
    // Text in 64ths of a pixel
    vec(lvoTextLength64),
};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

test "the jump table: the standard four, then this library's own" {
    try testing.expectEqual(@as(usize, 4 + @typeInfo(LVO).@"struct".decls.len), vectors.len);
    inline for (@typeInfo(LVO).@"struct".decls) |d| {
        const index: usize = @intCast(@divExact(-@field(LVO, d.name), exec.slot_size) - 1);
        try testing.expectEqual(vec(@field(@This(), "lvo" ++ d.name)), vectors[index]);
    }
}

test "every wrapper hands its parameters on, in order, to the call it is named after" {
    try exec.libraries.checkForwarding(@embedFile("graphics_lvo.zig"), LVO, &.{});
}
