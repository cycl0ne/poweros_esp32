// SPDX-License-Identifier: MPL-2.0
//! SetRPAttrs: changes a RastPort.

const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const Surface = rtg.Surface;
const RtgBitMap = rtg.RtgBitMap;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const _rastport = @import("_rastport.zig");
const RastPort = _rastport.RastPort;
const boundsOf = _rastport.boundsOf;
const packPen = _rastport.packPen;
const setPen = _rastport.setPen;
const draw = @import("../draw/_draw.zig");

/// Changes a RastPort.
///
/// SYNOPSIS:
/// ```zig
/// fn SetRPAttrs(gb: *GraphicsBase, rp: *RastPort, tags: ?[*]const TagItem) void
/// ```
///
/// SINCE: 0.4, `RPTAG_TextDirection` since 0.42 (drawing by it since
/// 0.61), `RPTAG_LetterSpacing` and `RPTAG_WordSpacing` since 0.58,
/// `RPTAG_BitMap` and `RPTAG_Surface` since 0.62 (main's 0.58),
/// `RPTAG_TextOrientation` since 0.65, `RPTAG_FractionalText` and
/// `RPTAG_TextFraction` since 0.67, `RPTAG_TextContext` and
/// `RPTAG_InkOverflow` since 0.68.
/// LVO -32.
///
/// INPUTS:
/// - `rp` - the RastPort to change.
/// - `tag_list` - what to change, or null for nothing:
///   - `RPTAG_APen`, `RPTAG_BPen` (u32, 0xAARRGGBB)
///   - `RPTAG_DrMd` (`DrawMode`)
///   - `RPTAG_ClipRect` (`*const Rect`), clamped to the surface
///   - `RPTAG_TextDirection` (`TEXTDIR_LEFT_TO_RIGHT` or
///     `TEXTDIR_RIGHT_TO_LEFT`; any other value is passed over) - how
///     the text drawn through the RastPort reads: since 0.61 a text
///     read from right to left is shaped so and drawn from the point to
///     the left (`Text`), and measured so.
///   - `RPTAG_LetterSpacing`, `RPTAG_WordSpacing` (`i32`, 64ths of a
///     pixel) - what the text calls put after each cluster, and after
///     each word separator as well; since 0.68 no letter spacing after
///     a cluster of a cursive script (`RPTAG_LetterSpacing`).
///   - `RPTAG_TextOrientation` (a `TEXTORIENT_` value; any other is
///     passed over) - whether the text drawn through the RastPort runs
///     along a line or down a column, and how its glyphs stand there.
///   - `RPTAG_FractionalText` (`bool`) - whether its text is set from
///     advances in 64ths of a pixel, each glyph at the whole pixel its
///     place rounds to.
///   - `RPTAG_TextFraction` (`i32`, 0 to 63; any other is passed over) -
///     the 64ths of a pixel the point stands past the cursor, for text
///     set from advances in 64ths. `RPTAG_Cursor` sets it to 0, so a
///     fraction for a new cursor comes after it in the list.
///   - `RPTAG_TextContext` (`*const TextContext`, 0 for none) - the text
///     before and after the one drawn, which it is shaped with; a copy
///     is kept, the texts it points to are the caller's to keep. One
///     whose text of some bytes has no address is taken as none.
///   - `RPTAG_InkOverflow` (`bool`) - whether `Text` draws the ink of
///     coverage and colour above and below the line's rows, and
///     `TextExtent` and `TextFit` count it.
///   - `RPTAG_BitMap` (`*RtgBitMap`), `RPTAG_Surface` (`*Surface`) - the
///     buffer it draws into from then on: a board's, or plain memory.
///     Null is passed over.
///
///   These are the same tags that make a RastPort, so what can be set at
///   birth can be changed afterwards and is spelled the same way.
///
/// RESULT:
/// Nothing. A tag this library does not know is passed over: a tag list is
/// often shared between calls, and refusing one would make sharing it an
/// error.
///
/// BEHAVIOR:
/// A pen is packed into the surface's format here, once, so that the
/// drawing path never converts a colour - which is the whole reason a pen
/// is set through a call rather than written into a field.
///
/// Another buffer (`RPTAG_BitMap`, `RPTAG_Surface`) is for a RastPort
/// that others hold and that has to follow what it draws on to a new
/// buffer - a window's, when its screen moves to another display. Its
/// pens are packed again in the new buffer's format, its clip is the
/// whole of the new buffer - an `RPTAG_ClipRect` after it in the same
/// list narrows that - and a batch open on its own buffer (`BeginDraw`)
/// goes along: what the batch gathered in the old buffer is handed on
/// now, and the new one is held until its `EndDraw`. A list of clip
/// targets stays as it is: it is whoever made it's to change. Where the
/// pens cannot be packed in the new buffer's format, nothing changes and
/// the RastPort's error is `GERR_BAD_FORMAT`. `RPTAG_Board` is passed
/// over: for a buffer of one's own, a RastPort of its own is cheap, and
/// it is what double buffering wants.
///
/// CONTEXT:
/// - Waits: for the RastPort's lock (`RPTAG_Lock`), with `RPTAG_BitMap`
///   or `RPTAG_Surface`; else no.
/// - Interrupts: no; it calls utility.library to walk the list.
/// - Locks: none needed; no spinlock may be held for another buffer.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated. A `Rect` passed in is copied, so the caller's may
/// be on its stack.
///
/// NOTES:
/// - A clip is clamped to the surface, so it can only ever narrow. Setting
///   one bigger than the surface sets the surface.
/// - A pen that cannot be packed for this surface is not applied, rather
///   than applied half way. It cannot happen through this call: a surface
///   whose format has no pen mapping never got a RastPort.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `GetRPAttrs`, `CreateRastPortTagList`, `RectFill`
///
/// EXAMPLES:
/// ```zig
/// // Draw two boxes in different colours with one RastPort.
/// gb.RectFill(rp, &first);
/// const change = [_]TagItem{
///     .{ .tag = sdk.graphics.RPTAG_APen, .data = sdk.graphics.penRGB(0, 0, 255) },
///     .{},
/// };
/// gb.SetRPAttrs(rp, &change);
/// gb.RectFill(rp, &second);
/// ```
pub fn SetRPAttrs(gb: *GraphicsBase, rp: *RastPort, tags: ?[*]const TagItem) void {
    const ub = gb.utility_base;
    rp.last_error = graphics.GERR_OK;
    var rest = tags;
    while (ub.NextTagItem(&rest)) |item| {
        switch (item.tag) {
            graphics.RPTAG_APen => setPen(rp, &rp.fg_pen, &rp.fg_packed, @truncate(item.data)),
            graphics.RPTAG_BPen => setPen(rp, &rp.bg_pen, &rp.bg_packed, @truncate(item.data)),
            graphics.RPTAG_DrMd => rp.draw_mode = @truncate(item.data),
            graphics.RPTAG_Cursor => {
                const at: *const graphics.Point = @ptrFromInt(item.data);
                rp.cp_x = at.x;
                rp.cp_y = at.y;
                rp.text_fraction = 0;
            },
            graphics.RPTAG_Font => rp.font = @ptrFromInt(item.data),
            graphics.RPTAG_TextStyle => rp.text_style = @truncate(item.data),
            graphics.RPTAG_TextDirection => {
                if (item.data <= graphics.TEXTDIR_RIGHT_TO_LEFT) rp.text_direction = @intCast(item.data);
            },
            graphics.RPTAG_TextOrientation => {
                if (item.data <= graphics.TEXTORIENT_SIDEWAYS_LEFT) rp.text_orientation = @intCast(item.data);
            },
            graphics.RPTAG_LetterSpacing => rp.letter_spacing = @bitCast(@as(u32, @truncate(item.data))),
            graphics.RPTAG_WordSpacing => rp.word_spacing = @bitCast(@as(u32, @truncate(item.data))),
            graphics.RPTAG_FractionalText => rp.fractional_text = item.data != 0,
            graphics.RPTAG_TextFraction => {
                if (item.data < 64) rp.text_fraction = @intCast(item.data);
            },
            graphics.RPTAG_TextContext => rp.text_context = _rastport.contextOf(@ptrFromInt(item.data)),
            graphics.RPTAG_InkOverflow => rp.ink_overflow = item.data != 0,
            graphics.RPTAG_LinePattern => {
                rp.line_pattern = @truncate(item.data);
                // Begun again, so two lines drawn with the same pattern
                // start the same way.
                rp.pattern_step = 0;
            },
            graphics.RPTAG_ClipRegion => {
                rp.clip_region = @ptrFromInt(item.data);
                rp.last_piece.rect = .{};
            },
            graphics.RPTAG_ClipTargets => {
                rp.clip_list = @ptrFromInt(item.data);
                rp.last_piece.rect = .{};
            },
            graphics.RPTAG_BackFill => rp.backfill = item.data,
            graphics.RPTAG_LineWidth => rp.line_width = @max(@as(u32, @truncate(item.data)), 1),
            graphics.RPTAG_Smooth => rp.smooth = item.data != 0,
            graphics.RPTAG_Lock => rp.lock = @ptrFromInt(item.data),
            // A copy, so the caller's may go; 0 is the pen again.
            graphics.RPTAG_FillStyle => if (!_rastport.setFill(gb, rp, @ptrFromInt(item.data))) {
                rp.last_error = graphics.GERR_NO_MEMORY;
            },
            graphics.RPTAG_ClipRect => {
                const asked: *const graphics.Rect = @ptrFromInt(item.data);
                // Clamped, so a clip narrows and never opens up.
                rp.clip = graphics.Rect.intersect(boundsOf(rp), asked.*);
            },
            graphics.RPTAG_BitMap => if (item.data != 0) {
                const bm: *RtgBitMap = @ptrFromInt(item.data);
                putOn(gb, rp, @ptrCast(bm), bm);
            },
            graphics.RPTAG_Surface => if (item.data != 0) putOn(gb, rp, @ptrFromInt(item.data), null),
            // Anything else is not this library's to act on. A tag list is
            // often shared between calls, so an unknown tag is passed over
            // rather than refused.
            else => {},
        }
    }
}

/// The RastPort put on another buffer: its pens packed in the buffer's
/// format, its clip the whole of it, the piece it last drew in forgotten,
/// and a batch open on its own buffer moved along. Nothing changes where
/// a pen cannot be packed in that format.
///
/// INPUTS:
/// - `gb` - the library.
/// - `rp` - the RastPort.
/// - `surface` - the new buffer's pixels.
/// - `bitmap` - the board's buffer behind them, or null for plain memory.
fn putOn(gb: *GraphicsBase, rp: *RastPort, surface: *Surface, bitmap: ?*RtgBitMap) void {
    const fg_packed = packPen(surface.format, rp.fg_pen);
    const bg_packed = packPen(surface.format, rp.bg_pen);
    if (fg_packed == null or bg_packed == null) {
        rp.last_error = graphics.GERR_BAD_FORMAT;
        return;
    }
    // Held, so no drawing call on it is half way through while its
    // buffer changes under it.
    const held = _rastport.hold(gb, rp);
    defer _rastport.letGo(gb, held);
    if (rp.draw_depth != 0) {
        if (rp.draw_held) |old| if (old == rp.bitmap) moveBatch(gb, rp, old, bitmap);
    }
    rp.surface = surface;
    rp.bitmap = bitmap;
    rp.fg_packed = fg_packed.?;
    rp.bg_packed = bg_packed.?;
    rp.clip = boundsOf(rp);
    rp.last_piece = .{ .rect = .{}, .surface = surface, .bitmap = bitmap, .dx = 0, .dy = 0 };
}

/// A batch open on a RastPort's own buffer taken to its new one: the old
/// buffer let go of as `EndDraw` lets go of it - what is gathered there
/// handed on once no other batch holds it - and the new one held as
/// `BeginDraw` holds it. A RastPort put on plain memory holds nothing.
///
/// INPUTS:
/// - `gb` - the library.
/// - `rp` - the RastPort, its lock held.
/// - `old` - the buffer the batch holds.
/// - `new` - the buffer it is put on, or null for plain memory.
fn moveBatch(gb: *GraphicsBase, rp: *RastPort, old: *RtgBitMap, new: ?*RtgBitMap) void {
    const sys = gb.sys_base;
    const area = taken: {
        sys.AcquireLock(&gb.draw_lock);
        defer sys.ReleaseLock(&gb.draw_lock);
        if (old.held == 0) break :taken null;
        old.held -= 1;
        if (old.held != 0) break :taken null;
        break :taken draw.takeArea(old);
    };
    // Sent with the lock let go: a driver may wait on its bus.
    if (area) |gathered| draw.refresh(gb, old, gathered);
    rp.draw_held = new;
    const bm = new orelse return;
    sys.AcquireLock(&gb.draw_lock);
    defer sys.ReleaseLock(&gb.draw_lock);
    bm.held += 1;
}
