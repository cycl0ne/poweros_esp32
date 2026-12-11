// SPDX-License-Identifier: MPL-2.0
//! GetRPAttrs: reads a RastPort.

const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const _rastport = @import("_rastport.zig");
const Pen = graphics.Pen;
const fonts = @import("../text/_text.zig");
const RastPort = _rastport.RastPort;
const boundsOf = _rastport.boundsOf;

/// Reads a RastPort.
///
/// SYNOPSIS:
/// ```zig
/// fn GetRPAttrs(gb: *GraphicsBase, rp: *RastPort, tags: ?[*]const TagItem) void
/// ```
///
/// SINCE: 0.4, `RPTAG_TextDirection` since 0.42, `RPTAG_LetterSpacing`
/// and `RPTAG_WordSpacing` since 0.58, `RPTAG_TextOrientation` since
/// 0.65, `RPTAG_FractionalText` and `RPTAG_TextFraction` since 0.67,
/// `RPTAG_TextContext` and `RPTAG_InkOverflow` since 0.68. LVO -36.
///
/// INPUTS:
/// - `rp` - the RastPort to read.
/// - `tag_list` - what to read. **Each `ti_Data` is a pointer to where that
///   value goes**, not the value:
///   - `RPTAG_APen`, `RPTAG_BPen`, `RPTAG_DrMd`, `RPTAG_Format`,
///     `RPTAG_TextDirection`, `RPTAG_TextOrientation` - `*u32`
///   - `RPTAG_FractionalText` - `*u32`, 1 where it is set, else 0
///   - `RPTAG_TextFraction` - `*i32`, 0 to 63
///   - `RPTAG_TextContext` - `*TextContext`, all null and 0 for none
///   - `RPTAG_InkOverflow` - `*u32`, 1 where it is set, else 0
///   - `RPTAG_LetterSpacing`, `RPTAG_WordSpacing` - `*i32`, 64ths of a
///     pixel
///   - `RPTAG_ClipRect`, `RPTAG_Bounds` - `*Rect`
///   - `RPTAG_Surface`, `RPTAG_BitMap` - `*usize`, and `BitMap` is 0 for a
///     surface that is plain memory
///
/// RESULT:
/// Nothing. What was asked for has been written where the tags pointed. A
/// tag this library does not know, or one whose `ti_Data` is null, is
/// passed over and nothing is written for it.
///
/// BEHAVIOR:
/// `RPTAG_Bounds` is the whole of the surface, 0,0 to its width and height,
/// and is the way to find out how big a display is - there is nothing else
/// that says. It is also what to fill to cover everything.
///
/// The surface's own properties - the bounds and the format - can be read
/// and not set, because they are the buffer's rather than the RastPort's.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no; it calls utility.library to walk the list.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated and nothing is kept. The pointers are the
/// caller's and are written to during the call only.
///
/// NOTES:
/// - The clip that comes back is the one in force, already clamped to the
///   surface - not what was asked for when it was set.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `SetRPAttrs`, `RectFill`
///
/// EXAMPLES:
/// ```zig
/// // Clear the whole display, whatever size it turns out to be.
/// var bounds: sdk.graphics.Rect = .{};
/// const ask = [_]TagItem{
///     .{ .tag = sdk.graphics.RPTAG_Bounds, .data = @intFromPtr(&bounds) },
///     .{},
/// };
/// gb.GetRPAttrs(rp, &ask);
/// gb.RectFill(rp, &bounds);
/// ```
pub fn GetRPAttrs(gb: *GraphicsBase, rp: *RastPort, tags: ?[*]const TagItem) void {
    const ub = gb.utility_base;
    var rest = tags;
    while (ub.NextTagItem(&rest)) |item| {
        // Every ti_Data here is where the answer goes, not the answer.
        if (item.data == 0) continue;
        switch (item.tag) {
            graphics.RPTAG_APen => @as(*Pen, @ptrFromInt(item.data)).* = rp.fg_pen,
            graphics.RPTAG_BPen => @as(*Pen, @ptrFromInt(item.data)).* = rp.bg_pen,
            graphics.RPTAG_DrMd => @as(*u32, @ptrFromInt(item.data)).* = rp.draw_mode,
            graphics.RPTAG_Cursor => @as(*graphics.Point, @ptrFromInt(item.data)).* =
                .{ .x = rp.cp_x, .y = rp.cp_y },
            graphics.RPTAG_ClipRect => @as(*graphics.Rect, @ptrFromInt(item.data)).* = rp.clip,
            graphics.RPTAG_Bounds => @as(*graphics.Rect, @ptrFromInt(item.data)).* = boundsOf(rp),
            graphics.RPTAG_Format => @as(*u32, @ptrFromInt(item.data)).* = @intFromEnum(rp.surface.format),
            graphics.RPTAG_Surface => @as(*usize, @ptrFromInt(item.data)).* = @intFromPtr(rp.surface),
            graphics.RPTAG_BitMap => @as(*usize, @ptrFromInt(item.data)).* = @intFromPtr(rp.bitmap),
            graphics.RPTAG_Font => @as(*usize, @ptrFromInt(item.data)).* = @intFromPtr(rp.font),
            graphics.RPTAG_TextStyle => @as(*u32, @ptrFromInt(item.data)).* = rp.text_style,
            graphics.RPTAG_TextDirection => @as(*u32, @ptrFromInt(item.data)).* = rp.text_direction,
            graphics.RPTAG_TextOrientation => @as(*u32, @ptrFromInt(item.data)).* = rp.text_orientation,
            graphics.RPTAG_LetterSpacing => @as(*i32, @ptrFromInt(item.data)).* = rp.letter_spacing,
            graphics.RPTAG_WordSpacing => @as(*i32, @ptrFromInt(item.data)).* = rp.word_spacing,
            graphics.RPTAG_FractionalText => @as(*u32, @ptrFromInt(item.data)).* = @intFromBool(rp.fractional_text),
            graphics.RPTAG_TextFraction => @as(*i32, @ptrFromInt(item.data)).* = rp.text_fraction,
            graphics.RPTAG_TextContext => @as(*graphics.TextContext, @ptrFromInt(item.data)).* = rp.text_context,
            graphics.RPTAG_InkOverflow => @as(*u32, @ptrFromInt(item.data)).* = @intFromBool(rp.ink_overflow),
            graphics.RPTAG_FontHeight => @as(*u32, @ptrFromInt(item.data)).* = fonts.metric(rp, graphics.RPTAG_FontHeight),
            graphics.RPTAG_FontBaseline => @as(*u32, @ptrFromInt(item.data)).* = fonts.metric(rp, graphics.RPTAG_FontBaseline),
            graphics.RPTAG_FontWidth => @as(*u32, @ptrFromInt(item.data)).* = fonts.metric(rp, graphics.RPTAG_FontWidth),
            graphics.RPTAG_FontProportional => @as(*u32, @ptrFromInt(item.data)).* = fonts.metric(rp, graphics.RPTAG_FontProportional),
            graphics.RPTAG_LinePattern => @as(*u32, @ptrFromInt(item.data)).* = rp.line_pattern,
            graphics.RPTAG_ClipRegion => @as(*usize, @ptrFromInt(item.data)).* = @intFromPtr(rp.clip_region),
            graphics.RPTAG_ClipTargets => @as(*usize, @ptrFromInt(item.data)).* = @intFromPtr(rp.clip_list),
            graphics.RPTAG_BackFill => @as(*usize, @ptrFromInt(item.data)).* = rp.backfill,
            graphics.RPTAG_FillStyle => @as(*usize, @ptrFromInt(item.data)).* = @intFromPtr(rp.fill),
            graphics.RPTAG_LineWidth => @as(*u32, @ptrFromInt(item.data)).* = rp.line_width,
            graphics.RPTAG_Smooth => @as(*u32, @ptrFromInt(item.data)).* = @intFromBool(rp.smooth),
            graphics.RPTAG_Lock => @as(*usize, @ptrFromInt(item.data)).* = @intFromPtr(rp.lock),
            graphics.RPTAG_LastError => @as(*i32, @ptrFromInt(item.data)).* = rp.last_error,
            else => {},
        }
    }
}
